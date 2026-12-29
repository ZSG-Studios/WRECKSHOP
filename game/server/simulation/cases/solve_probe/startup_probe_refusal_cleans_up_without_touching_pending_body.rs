#[test]
fn startup_probe_refusal_cleans_up_without_touching_pending_body() {
    let mut blocked = idle_authority();
    let world = blocked.world_mut();
    let context_2d = two_d::active_default(world).unwrap();
    let context_3d = three_d::active_default(world).unwrap();
    let unrelated = world
        .spawn((p2::RigidBody::Dynamic, Transform::default()))
        .id();
    assert_eq!(
        ProbeCapture::arm(world).err(),
        Some(ProbeError::PendingRigidBodies)
    );
    assert!(world.get::<p2::RigidBody>(unrelated).is_some());
    assert!(world.get::<p2::RapierRigidBodyHandle>(unrelated).is_none());
    let two = world.get::<p2::RapierRigidBodySet>(context_2d).unwrap();
    let three = world.get::<p3::RapierRigidBodySet>(context_3d).unwrap();
    assert!(two.bodies.is_empty() && two.entity2body().is_empty());
    assert!(three.bodies.is_empty() && three.entity2body().is_empty());
    assert_eq!(
        world
            .query_filtered::<Entity, With<ProbeMarker>>()
            .iter(world)
            .count(),
        0
    );

    let mut partial = idle_authority();
    let world = partial.world_mut();
    let context_2d = two_d::active_default(world).unwrap();
    let context_3d = three_d::active_default(world).unwrap();
    // The 2D body can initialize, but 3D mass finalization needs this component.
    // Restore it before any app update so ordinary Rapier cleanup can run.
    let colliders = world
        .entity_mut(context_3d)
        .take::<p3::RapierContextColliders>()
        .unwrap();
    assert_eq!(
        ProbeCapture::arm(world).err(),
        Some(ProbeError::MissingContext)
    );
    world.entity_mut(context_3d).insert(colliders);
    assert_eq!(
        world
            .query_filtered::<Entity, With<ProbeMarker>>()
            .iter(world)
            .count(),
        0
    );
    let two = world.get::<p2::RapierRigidBodySet>(context_2d).unwrap();
    let three = world.get::<p3::RapierRigidBodySet>(context_3d).unwrap();
    assert_eq!((two.bodies.len(), two.entity2body().len()), (1, 1));
    assert_eq!((three.bodies.len(), three.entity2body().len()), (1, 1));
    let (&entity_2d, &handle_2d) = two.entity2body().iter().next().unwrap();
    let (&entity_3d, &handle_3d) = three.entity2body().iter().next().unwrap();
    assert_eq!(
        two.bodies.get(handle_2d).unwrap().user_data,
        u128::from(entity_2d.to_bits())
    );
    assert_eq!(
        three.bodies.get(handle_3d).unwrap().user_data,
        u128::from(entity_3d.to_bits())
    );
    let timeline = world.resource::<LocalTimeline>().tick().0;

    // The real PostUpdate removal path must clear backend state even
    // while Idle, before any subsequent fixed visit is possible.
    partial.update();
    let world = partial.world();
    assert_eq!(
        *world.resource::<State<SessionState>>().get(),
        SessionState::Idle
    );
    assert_eq!(world.resource::<LocalTimeline>().tick().0, timeline);
    assert_eq!(world.resource::<super::super::Tick>().committed(), 0);
    let two = world.get::<p2::RapierRigidBodySet>(context_2d).unwrap();
    let three = world.get::<p3::RapierRigidBodySet>(context_3d).unwrap();
    assert!(two.bodies.is_empty() && two.entity2body().is_empty());
    assert!(three.bodies.is_empty() && three.entity2body().is_empty());
}
