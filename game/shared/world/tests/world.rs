//! 0A rule cases. Expected values come from the plan and hand arithmetic.
//! W10, W16 and W17 need private state and sit beside the code they check.
use std::{
    f32::consts::{FRAC_PI_2, FRAC_PI_4},
    num::NonZero,
};

use bevy_transform::components::{GlobalTransform, Transform};
use wreckshop_world::*;

const OWNER: Owner = Owner(NonZero::<u32>::MIN);

fn id(value: u64) -> ObjectId {
    ObjectId(NonZero::new(value).unwrap())
}

fn world() -> ObjectWorld {
    assert_eq!(start_compute_workers(NonZero::new(4).unwrap()), 4);
    ObjectWorld::new(WorldId(NonZero::<u64>::MIN), Realm::Server).unwrap()
}

fn prop(value: u64, parent: Option<Handle>, local: Transform) -> ObjectSpec {
    ObjectSpec {
        id: id(value),
        kind: Kind::Prop,
        owner: OWNER,
        parent,
        local,
    }
}

/// A at (2, 0, 0) with child B at local (0, 3, 0).
fn parent_and_child() -> (ObjectWorld, Handle, Handle) {
    let mut world = world();
    let a = world
        .create(prop(1, None, Transform::from_xyz(2.0, 0.0, 0.0)))
        .unwrap();
    let b = world
        .create(prop(2, Some(a), Transform::from_xyz(0.0, 3.0, 0.0)))
        .unwrap();
    (world, a, b)
}

/// B detached, A destroyed and C created in A's slot. Returns A's old handle.
fn after_reuse() -> (ObjectWorld, Handle, Handle, Handle) {
    let (mut world, a, b) = parent_and_child();
    world.detach(b).unwrap();
    world.destroy(a).unwrap();
    let c = world
        .create(prop(3, None, Transform::from_xyz(-4.0, 1.0, 0.0)))
        .unwrap();
    world.update();
    (world, a, b, c)
}

/// A turned +90 degrees about Y, with a child one metre along its forward axis.
fn rotated_parent_and_child() -> (ObjectWorld, Handle) {
    let mut world = world();
    let mut turned = Transform::from_xyz(2.0, 0.0, 0.0);
    turned.rotate_y(FRAC_PI_2);
    let a = world.create(prop(1, None, turned)).unwrap();
    let child = world
        .create(prop(2, Some(a), Transform::from_xyz(0.0, 0.0, -1.0)))
        .unwrap();
    (world, child)
}

fn position(pose: GlobalTransform) -> [f32; 3] {
    pose.translation().to_array()
}

#[track_caller]
fn assert_close<const N: usize>(actual: [f32; N], expected: [f32; N]) {
    for (left, right) in actual.into_iter().zip(expected) {
        assert!(
            (left - right).abs() <= 1e-6,
            "{actual:?} is not {expected:?}"
        );
    }
}

#[track_caller]
fn assert_unchanged(before: &[String], world: &mut ObjectWorld) {
    world.update();
    assert_eq!(first_difference(before, &world.report()), None);
}

include!("cases/world/w01_child_pose_follows_its_parent.rs");

include!("cases/world/w02_rotated_parent_turns_forward_to_negative_x.rs");

include!("cases/world/w03_cycle_changes_nothing.rs");

include!("cases/world/w04_self_parent_changes_nothing.rs");

include!("cases/world/w05_detach_before_any_update_keeps_the_world_pose.rs");

include!("cases/world/w06_detach_keeps_position_and_rotation.rs");

include!("cases/world/w07_destroying_a_parent_is_refused.rs");

include!("cases/world/w08_destroyed_slot_is_reused_with_a_new_generation.rs");

include!("cases/world/w09_old_handle_is_refused_by_every_operation.rs");

include!("cases/world/w11_invalid_create_adds_nothing.rs");

fn record(value: u64, parent: Option<u64>, x: f32, y: f32) -> ObjectRecord {
    ObjectRecord {
        id: id(value),
        kind: Kind::Prop,
        owner: OWNER,
        parent: parent.map(id),
        local: Transform::from_xyz(x, y, 0.0),
    }
}

include!("cases/world/w12_snapshot_holds_only_live_objects.rs");

include!("cases/world/w13_restore_uses_a_new_epoch.rs");

include!("cases/world/w14_invalid_snapshot_is_refused.rs");

include!("cases/world/w15_first_difference_names_the_line.rs");

/// Refuses to detach object 2, and leaves a world that can still be restored.
#[track_caller]
fn assert_detach_refused(parent: Transform, child: Transform) {
    let mut world = world();
    let a = world.create(prop(1, None, parent)).unwrap();
    let b = world.create(prop(2, Some(a), child)).unwrap();
    world.update();
    let before = world.report();
    assert_eq!(world.detach(b), Err(WorldError::InvalidTransform(id(2))));
    assert_unchanged(&before, &mut world);
    assert_eq!(world.parent(b), Ok(Some(id(1))));
    assert_eq!(world.local(b), Ok(child));
    assert_eq!(
        world.events(),
        [
            WorldEvent::Created {
                id: id(1),
                parent: None
            },
            WorldEvent::Created {
                id: id(2),
                parent: Some(id(1))
            },
        ]
    );
    assert!(ObjectWorld::restore(&world.snapshot(), Realm::Server).is_ok());
}

include!("cases/world/w18_detach_from_a_zero_scale_parent_is_refused.rs");

include!("cases/world/w19_detach_that_overflows_is_refused.rs");

include!("cases/world/w20_detach_without_a_parent_is_refused.rs");

include!("cases/world/w21_invalid_move_changes_nothing.rs");

include!("cases/world/w22_reparent_event_names_child_and_parent.rs");

/// A at (2, 0, 0), stretched along X, and B's local transform turned about Z.
fn stretched_parent_and_child(stretch: f32, turn: f32) -> (Transform, Transform) {
    let mut parent = Transform::from_xyz(2.0, 0.0, 0.0);
    parent.scale = [stretch, 1.0, 1.0].into();
    let mut child = Transform::from_xyz(1.0, 3.0, 0.0);
    child.rotate_z(turn);
    (parent, child)
}

include!("cases/world/w23_detach_of_a_sheared_pose_is_refused.rs");

include!("cases/world/w24_detach_from_an_unequal_scale_keeps_an_unsheared_pose.rs");
