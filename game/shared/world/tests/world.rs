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

#[test]
fn w01_child_pose_follows_its_parent() {
    let (mut world, _, b) = parent_and_child();
    world.update();
    assert_eq!(position(world.pose(b).unwrap()), [2.0, 3.0, 0.0]);
}

#[test]
fn w02_rotated_parent_turns_forward_to_negative_x() {
    let (mut world, child) = rotated_parent_and_child();
    world.update();
    assert_close(position(world.pose(child).unwrap()), [1.0, 0.0, 0.0]);
}

#[test]
fn w03_cycle_changes_nothing() {
    let (mut world, a, b) = parent_and_child();
    world.update();
    let before = world.report();
    assert_eq!(
        world.reparent(a, b),
        Err(WorldError::Cycle {
            child: id(1),
            parent: id(2)
        })
    );
    assert_unchanged(&before, &mut world);

    // The refusal must not block a valid move: (2, 3, 0) plus local (1, 0, 0).
    let c = world
        .create(prop(3, None, Transform::from_xyz(1.0, 0.0, 0.0)))
        .unwrap();
    world.reparent(c, b).unwrap();
    world.update();
    assert_eq!(world.parent(c).unwrap(), Some(id(2)));
    assert_eq!(position(world.pose(c).unwrap()), [3.0, 3.0, 0.0]);
}

#[test]
fn w04_self_parent_changes_nothing() {
    let (mut world, a, _) = parent_and_child();
    world.update();
    let before = world.report();
    assert_eq!(
        world.reparent(a, a),
        Err(WorldError::Cycle {
            child: id(1),
            parent: id(1)
        })
    );
    assert_unchanged(&before, &mut world);
}

#[test]
fn w05_detach_before_any_update_keeps_the_world_pose() {
    let (mut world, _, b) = parent_and_child();
    world.detach(b).unwrap();
    world.update();
    assert_eq!(world.parent(b).unwrap(), None);
    assert_eq!(world.local(b).unwrap(), Transform::from_xyz(2.0, 3.0, 0.0));
    assert_eq!(position(world.pose(b).unwrap()), [2.0, 3.0, 0.0]);
}

#[test]
fn w06_detach_keeps_position_and_rotation() {
    let (mut world, child) = rotated_parent_and_child();
    world.detach(child).unwrap();
    world.update();
    let pose = world.pose(child).unwrap();
    assert_close(position(pose), [1.0, 0.0, 0.0]);
    // Half of 90 degrees about Y: sine and cosine of 45 degrees.
    assert_close(
        pose.rotation().to_array(),
        [0.0, 0.707_106_77, 0.0, 0.707_106_77],
    );
}

#[test]
fn w07_destroying_a_parent_is_refused() {
    let (mut world, a, b) = parent_and_child();
    world.update();
    let before = world.report();
    assert_eq!(world.destroy(a), Err(WorldError::HasChildren(id(1))));
    assert_unchanged(&before, &mut world);
    assert_eq!(world.resolve(id(1)), Ok(a));
    assert_eq!(world.resolve(id(2)), Ok(b));
}

#[test]
fn w08_destroyed_slot_is_reused_with_a_new_generation() {
    let (_, a, _, c) = after_reuse();
    assert_eq!(c.slot(), a.slot());
    assert_eq!(a.generation().get(), 1);
    assert_eq!(c.generation().get(), 2);
}

#[test]
fn w09_old_handle_is_refused_by_every_operation() {
    let (mut world, a, b, c) = after_reuse();
    let before = world.report();
    let stale = WorldError::Stale(HandleField::Generation);
    assert_eq!(world.move_to(a, [9.0, 9.0, 9.0]), Err(stale));
    assert_eq!(world.reparent(a, b), Err(stale));
    assert_eq!(world.reparent(b, a), Err(stale));
    assert_eq!(world.detach(a), Err(stale));
    assert_eq!(world.destroy(a), Err(stale));
    assert_eq!(world.pose(a), Err(stale));
    assert_unchanged(&before, &mut world);
    assert_eq!(position(world.pose(c).unwrap()), [-4.0, 1.0, 0.0]);
}

#[test]
fn w11_invalid_create_adds_nothing() {
    let (mut world, a, _, _) = after_reuse();
    let before = world.report();
    let origin = Transform::from_xyz(0.0, 0.0, 0.0);
    assert_eq!(
        world.create(prop(2, None, origin)),
        Err(WorldError::DuplicateId(id(2)))
    );
    assert_eq!(
        world.create(prop(4, None, Transform::from_xyz(f32::NAN, 0.0, 0.0))),
        Err(WorldError::InvalidTransform(id(4)))
    );
    assert_eq!(
        world.create(prop(4, Some(a), origin)),
        Err(WorldError::Stale(HandleField::Generation))
    );
    assert_unchanged(&before, &mut world);
    assert_eq!(world.resolve(id(4)), Err(WorldError::UnknownId(id(4))));
}

fn record(value: u64, parent: Option<u64>, x: f32, y: f32) -> ObjectRecord {
    ObjectRecord {
        id: id(value),
        kind: Kind::Prop,
        owner: OWNER,
        parent: parent.map(id),
        local: Transform::from_xyz(x, y, 0.0),
    }
}

#[test]
fn w12_snapshot_holds_only_live_objects() {
    let (world, ..) = after_reuse();
    assert_eq!(
        world.snapshot(),
        Snapshot {
            world: WorldId(NonZero::<u64>::MIN),
            objects: vec![record(2, None, 2.0, 3.0), record(3, None, -4.0, 1.0)],
        }
    );
}

#[test]
fn w13_restore_uses_a_new_epoch() {
    let (world, a, b, c) = after_reuse();
    let snapshot = world.snapshot();
    let mut restored = ObjectWorld::restore(&snapshot, Realm::Server).unwrap();
    restored.update();

    let new_b = restored.resolve(id(2)).unwrap();
    let new_c = restored.resolve(id(3)).unwrap();
    assert_eq!(position(restored.pose(new_b).unwrap()), [2.0, 3.0, 0.0]);
    assert_eq!(position(restored.pose(new_c).unwrap()), [-4.0, 1.0, 0.0]);
    assert_eq!(restored.resolve(id(1)), Err(WorldError::UnknownId(id(1))));
    assert!(restored.events().is_empty());
    assert_eq!(restored.snapshot(), snapshot);

    // A's first handle and the new B share slot and generation. Only the epoch differs.
    assert_eq!(
        (new_b.slot(), new_b.generation()),
        (a.slot(), a.generation())
    );
    for old in [a, b, c] {
        assert_eq!(
            restored.pose(old),
            Err(WorldError::Stale(HandleField::Epoch))
        );
        assert_eq!(
            restored.destroy(old),
            Err(WorldError::Stale(HandleField::Epoch))
        );
    }
}

#[test]
fn w14_invalid_snapshot_is_refused() {
    let cases = [
        (
            vec![record(2, None, 0.0, 0.0), record(2, None, 1.0, 0.0)],
            SnapshotError::DuplicateId(id(2)),
        ),
        (
            vec![record(2, Some(9), 0.0, 0.0)],
            SnapshotError::MissingParent {
                child: id(2),
                parent: id(9),
            },
        ),
        (
            vec![record(2, Some(3), 0.0, 0.0), record(3, Some(2), 0.0, 0.0)],
            SnapshotError::Cycle(id(2)),
        ),
        (
            vec![record(2, None, f32::INFINITY, 0.0)],
            SnapshotError::InvalidTransform(id(2)),
        ),
    ];
    for (objects, expected) in cases {
        let snapshot = Snapshot {
            world: WorldId(NonZero::<u64>::MIN),
            objects,
        };
        assert_eq!(
            ObjectWorld::restore(&snapshot, Realm::Server).err(),
            Some(WorldError::InvalidSnapshot(expected))
        );
    }
}

#[test]
fn w15_first_difference_names_the_line() {
    let lines = |text: &str| text.split(' ').map(String::from).collect::<Vec<_>>();
    assert_eq!(first_difference(&lines("a b c"), &lines("a b c")), None);
    assert_eq!(
        first_difference(&lines("a b c"), &lines("a x y")),
        Some(Difference {
            line: 2,
            expected: Some("b".into()),
            actual: Some("x".into())
        })
    );
    assert_eq!(
        first_difference(&lines("a b"), &lines("a")),
        Some(Difference {
            line: 2,
            expected: Some("b".into()),
            actual: None
        })
    );
}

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

#[test]
fn w18_detach_from_a_zero_scale_parent_is_refused() {
    let mut flat = Transform::from_xyz(2.0, 0.0, 0.0);
    flat.scale = [0.0; 3].into();
    assert_detach_refused(flat, Transform::from_xyz(0.0, 3.0, 0.0));
}

#[test]
fn w19_detach_that_overflows_is_refused() {
    // Each position is finite. Their sum, 6e38, is above the f32 limit of 3.4e38.
    let far = Transform::from_xyz(3e38, 0.0, 0.0);
    assert_detach_refused(far, far);
}

#[test]
fn w20_detach_without_a_parent_is_refused() {
    let (mut world, a, _) = parent_and_child();
    world.update();
    let before = world.report();
    assert_eq!(world.detach(a), Err(WorldError::NotAttached(id(1))));
    assert_unchanged(&before, &mut world);
}

#[test]
fn w21_invalid_move_changes_nothing() {
    let (mut world, _, b) = parent_and_child();
    world.update();
    let before = world.report();
    for bad in [f32::NAN, f32::INFINITY, f32::NEG_INFINITY] {
        assert_eq!(
            world.move_to(b, [0.0, bad, 0.0]),
            Err(WorldError::InvalidTransform(id(2)))
        );
    }
    assert_unchanged(&before, &mut world);
    assert_eq!(world.local(b), Ok(Transform::from_xyz(0.0, 3.0, 0.0)));
}

#[test]
fn w22_reparent_event_names_child_and_parent() {
    let (mut world, _, b) = parent_and_child();
    let c = world
        .create(prop(3, None, Transform::from_xyz(1.0, 0.0, 0.0)))
        .unwrap();
    world.reparent(c, b).unwrap();
    world.update();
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
            WorldEvent::Created {
                id: id(3),
                parent: None
            },
            WorldEvent::Reparented {
                id: id(3),
                parent: id(2)
            },
        ]
    );
    // Line 1 names the world, so the fourth event is line 5.
    assert_eq!(world.report()[4], "event reparented 3 parent 2");
}

/// A at (2, 0, 0), stretched along X, and B's local transform turned about Z.
fn stretched_parent_and_child(stretch: f32, turn: f32) -> (Transform, Transform) {
    let mut parent = Transform::from_xyz(2.0, 0.0, 0.0);
    parent.scale = [stretch, 1.0, 1.0].into();
    let mut child = Transform::from_xyz(1.0, 3.0, 0.0);
    child.rotate_z(turn);
    (parent, child)
}

#[test]
fn w23_detach_of_a_sheared_pose_is_refused() {
    // Stretching X by 1.05 turns B's X axis from 45 to atan(1 / 1.05) = 43.6 degrees
    // and its Y axis from 135 to 136.4, which no rotation and scale can give.
    // At 1.0001 each axis turns by 5e-5 radians, five times the tolerance.
    for stretch in [1.05, 1.0001] {
        let (parent, child) = stretched_parent_and_child(stretch, FRAC_PI_4);
        assert_detach_refused(parent, child);
    }
}

#[test]
fn w24_detach_from_an_unequal_scale_keeps_an_unsheared_pose() {
    // Turned 90 degrees, B's Y axis lies along A's X axis and takes its stretch.
    let (parent, child) = stretched_parent_and_child(1.05, FRAC_PI_2);
    let mut world = world();
    let a = world.create(prop(1, None, parent)).unwrap();
    let b = world.create(prop(2, Some(a), child)).unwrap();
    world.detach(b).unwrap();
    world.update();
    assert_eq!(world.parent(b), Ok(None));

    let local = world.local(b).unwrap();
    // 2 + 1.05 * 1 along X.
    assert_close(local.translation.to_array(), [3.05, 3.0, 0.0]);
    assert_close(local.scale.to_array(), [1.0, 1.05, 1.0]);
    assert_close(
        local.rotation.to_array(),
        [0.0, 0.0, 0.707_106_77, 0.707_106_77],
    );
    // One metre up B's Y axis is 1.05 metres along negative X.
    let tip = world
        .pose(b)
        .unwrap()
        .transform_point([0.0, 1.0, 0.0].into());
    assert_close(tip.to_array(), [2.0, 3.0, 0.0]);
}
