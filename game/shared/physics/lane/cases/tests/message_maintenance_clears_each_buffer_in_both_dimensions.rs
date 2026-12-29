#[test]
fn message_maintenance_clears_each_buffer_in_both_dimensions() {
    let mut app = headless(-100, true, true);
    let b = app.world_mut().spawn_empty().id();
    macro_rules! seed_and_check {
        ($binding:ident, $types:ident, $vector:ident) => {{
            // Writeback resolves mass messages through a registered rigid body.
            let a = app
                .world_mut()
                .spawn(($types::RigidBody::Fixed, Transform::from_xyz(1.0, 0.0, 0.0)))
                .id();
            advance(&mut app, 1);
            assert!(
                app.world()
                    .get::<$types::RapierContextEntityLink>(a)
                    .is_some()
            );
            assert!(
                app.world()
                    .get::<$types::RapierRigidBodyHandle>(a)
                    .is_some()
            );
            app.world_mut()
                .write_message($types::CollisionEvent::Started(
                    a,
                    b,
                    $binding::rapier::geometry::CollisionEventFlags::empty(),
                ));
            app.world_mut().write_message($types::ContactForceEvent {
                collider1: a,
                collider2: b,
                total_force: $vector::X,
                total_force_magnitude: 1.0,
                max_force_direction: $vector::X,
                max_force_magnitude: 1.0,
                started: true,
            });
            app.world_mut()
                .write_message($types::MassModifiedMessage(a));
            assert_eq!(
                app.world()
                    .resource::<Messages<$types::CollisionEvent>>()
                    .len(),
                1
            );
            assert_eq!(
                app.world()
                    .resource::<Messages<$types::ContactForceEvent>>()
                    .len(),
                1
            );
            assert_eq!(
                app.world()
                    .resource::<Messages<$types::MassModifiedMessage>>()
                    .len(),
                1
            );
            for _ in 0..4 {
                advance(&mut app, 4);
            }
            assert!(
                app.world()
                    .resource::<Messages<$types::CollisionEvent>>()
                    .is_empty()
            );
            assert!(
                app.world()
                    .resource::<Messages<$types::ContactForceEvent>>()
                    .is_empty()
            );
            assert!(
                app.world()
                    .resource::<Messages<$types::MassModifiedMessage>>()
                    .is_empty()
            );
        }};
    }
    seed_and_check!(bevy_rapier2d, physics2d, Vec2);
    seed_and_check!(bevy_rapier3d, physics3d, Vec3);
}
