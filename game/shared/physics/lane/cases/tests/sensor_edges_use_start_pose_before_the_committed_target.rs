#[test]
fn sensor_edges_use_start_pose_before_the_committed_target() {
    const OUTSIDE: Contact = Contact {
        began: false,
        ended: false,
        overlapping: false,
    };
    const INSIDE: Contact = Contact {
        overlapping: true,
        ..OUTSIDE
    };
    const ENTRY: Contact = Contact {
        began: true,
        ..INSIDE
    };
    const EXIT: Contact = Contact {
        ended: true,
        ..OUTSIDE
    };

    // The 50 mm sensor and 25 mm body half-widths give a 75 mm overlap
    // threshold. The narrow phase uses the start pose, before the target
    // is integrated. These rows are mirrored for the return traversal.
    let samples = [
        (-100, -90, OUTSIDE),
        (-90, -80, OUTSIDE),
        (-80, -70, OUTSIDE),
        (-70, -60, ENTRY),
        (-60, -60, INSIDE),
        (-60, -60, INSIDE),
        (-60, -60, INSIDE),
        (-60, -50, INSIDE),
        (-50, -40, INSIDE),
        (-40, -30, INSIDE),
        (-30, -20, INSIDE),
        (-20, -10, INSIDE),
        (-10, 0, INSIDE),
        (0, 10, INSIDE),
        (10, 20, INSIDE),
        (20, 30, INSIDE),
        (30, 40, INSIDE),
        (40, 50, INSIDE),
        (50, 60, INSIDE),
        (60, 70, INSIDE),
        (70, 80, INSIDE),
        (80, 90, EXIT),
        (90, 90, OUTSIDE),
        (90, 100, OUTSIDE),
    ];
    let mut app = headless(-100, true, true);
    let mut cursor = app
        .world()
        .resource::<Messages<physics3d::CollisionEvent>>()
        .get_cursor_current();
    let assert_pose = |app: &App, expected_mm: i32, phase: &str| {
        let world = app.world();
        let lane = world.resource::<Lane>();
        assert_eq!(lane.x_mm(), expected_mm, "{phase} lane X in mm");
        let x_mm = world.get::<Transform>(lane.body).unwrap().translation.x * 1_000.0;
        assert!(
            (x_mm - expected_mm as f32).abs() < 0.001,
            "{phase} body X in mm: expected {expected_mm}, got {x_mm}",
        );
    };

    for direction in [1, -1] {
        for (sample_x, committed_x, expected) in samples {
            let sample_x = direction * sample_x;
            let committed_x = direction * committed_x;
            assert_pose(&app, sample_x, "start");
            if committed_x != sample_x {
                assert!(app.world_mut().resource_mut::<Lane>().queue_step(direction));
            }
            advance(&mut app, 1);
            assert_pose(&app, committed_x, "committed");

            let world = app.world();
            let lane = world.resource::<Lane>();
            assert_eq!(
                lane.contact(),
                expected,
                "lane contact at start {sample_x} mm, committed {committed_x} mm",
            );
            let raw = cursor
                .read(world.resource::<Messages<physics3d::CollisionEvent>>())
                .filter_map(|event| match *event {
                    physics3d::CollisionEvent::Started(a, b, _) if matches_pair(lane, a, b) => {
                        Some(true)
                    }
                    physics3d::CollisionEvent::Stopped(a, b, _) if matches_pair(lane, a, b) => {
                        Some(false)
                    }
                    _ => None,
                });
            let expected_edges = [
                expected.began.then_some(true),
                expected.ended.then_some(false),
            ];
            assert!(
                raw.eq(expected_edges.into_iter().flatten()),
                "raw Rapier edges at start {sample_x} mm, committed {committed_x} mm",
            );
        }
    }
}
