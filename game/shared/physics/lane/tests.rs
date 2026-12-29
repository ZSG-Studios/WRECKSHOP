use super::*;
use bevy::time::TimeUpdateStrategy;

const EXPECTED_PERIOD: std::time::Duration = std::time::Duration::from_nanos(16_666_667);
const CROSSINGS: u32 = 10_000;
const TICKS_PER_CROSSING: u32 = 20;
const TICKS_PER_UPDATE: u32 = 4;

#[derive(Resource, Default)]
struct Drive {
    limit: u32,
    ticks: u32,
    observed_tick: u32,
    pair_enabled: bool,
    began: u32,
    ended: u32,
    raw_began: u32,
    raw_ended: u32,
}

fn headless(x_mm: i32, pair_enabled: bool, cleanup: bool) -> App {
    let mut app = App::new();
    app.add_plugins((MinimalPlugins, TransformPlugin))
        .insert_resource(Time::<Fixed>::from_duration(TICK_DURATION));
    if cleanup {
        register(&mut app);
    } else {
        install(&mut app);
    }
    app.add_systems(Startup, move |mut commands: Commands| {
        let lane = spawn_pair(&mut commands, x_mm, pair_enabled);
        commands.insert_resource(lane);
    });
    app.finish();
    app.cleanup();
    app.insert_resource(TimeUpdateStrategy::ManualDuration(
        std::time::Duration::ZERO,
    ));
    app.update();
    app
}

#[test]
fn lane_and_rapier_use_the_expected_sixty_hertz_period() {
    let app = headless(-100, true, true);
    let world = app.world();
    assert_eq!(world.resource::<Time<Fixed>>().timestep(), EXPECTED_PERIOD);
    assert!(matches!(
        world.resource::<physics2d::TimestepMode>(),
        physics2d::TimestepMode::Fixed { dt, substeps: 1 } if *dt == EXPECTED_PERIOD.as_secs_f32()
    ));
    assert!(matches!(
        world.resource::<physics3d::TimestepMode>(),
        physics3d::TimestepMode::Fixed { dt, substeps: 1 } if *dt == EXPECTED_PERIOD.as_secs_f32()
    ));
}

fn advance(app: &mut App, ticks: u32) {
    let step = app.world().resource::<Time<Fixed>>().timestep();
    app.insert_resource(TimeUpdateStrategy::ManualDuration(step * ticks));
    app.update();
}

fn drive(mut drive: ResMut<Drive>, mut lane: ResMut<Lane>) {
    if drive.ticks == drive.limit {
        return;
    }
    let direction = if (drive.ticks / TICKS_PER_CROSSING).is_multiple_of(2) {
        1
    } else {
        -1
    };
    assert!(lane.queue_step(direction));
    drive.ticks += 1;
}

fn observe(
    lane: Res<Lane>,
    mut drive: ResMut<Drive>,
    mut cursor: MessageReader<physics3d::CollisionEvent>,
) {
    let tick = drive.ticks;
    let traversing = tick > drive.observed_tick;
    assert_eq!(tick, drive.observed_tick + u32::from(traversing));
    drive.observed_tick = tick;
    let preceding = tick.saturating_sub(1) / TICKS_PER_CROSSING;
    let raw_before = (drive.raw_began, drive.raw_ended);
    for event in cursor.read() {
        let (a, b, started) = match *event {
            physics3d::CollisionEvent::Started(a, b, _) => (a, b, true),
            physics3d::CollisionEvent::Stopped(a, b, _) => (a, b, false),
        };
        if !matches_pair(&lane, a, b) {
            continue;
        }
        assert!(
            traversing && drive.pair_enabled,
            "unexpected pair event at tick {tick}"
        );
        assert_eq!(
            (drive.raw_began, drive.raw_ended),
            (preceding + u32::from(!started), preceding),
            "out-of-order or extra pair event at tick {tick}",
        );
        drive.raw_began += u32::from(started);
        drive.raw_ended += u32::from(!started);
    }

    let contact = lane.contact();
    drive.began += u32::from(contact.began);
    drive.ended += u32::from(contact.ended);
    assert_eq!(
        (
            u32::from(contact.began),
            u32::from(contact.ended),
            contact.overlapping
        ),
        (
            drive.raw_began - raw_before.0,
            drive.raw_ended - raw_before.1,
            drive.raw_began > drive.raw_ended,
        ),
        "lane and raw pair observations differ at tick {tick}",
    );
    if traversing && tick.is_multiple_of(TICKS_PER_CROSSING) {
        let expected = (preceding + 1) * u32::from(drive.pair_enabled);
        assert_eq!(
            (drive.raw_began, drive.raw_ended),
            (expected, expected),
            "missing pair edge at the end of the traversal at tick {tick}",
        );
    }
}

fn crossings(count: u32, pair_enabled: bool, cleanup: bool) -> (App, usize, usize) {
    let mut app = headless(-100, pair_enabled, cleanup);
    let total = count * TICKS_PER_CROSSING;
    app.insert_resource(Drive {
        limit: total,
        pair_enabled,
        ..default()
    })
    .add_systems(
        FixedUpdate,
        (drive.before(LaneSet::Apply), observe.after(LaneSet::Finish)),
    );
    let len = |app: &App| {
        app.world()
            .resource::<Messages<physics3d::CollisionEvent>>()
            .len()
    };
    let initial = len(&app);
    assert_eq!(initial, 0);
    let mut peak = initial;
    let step = app.world().resource::<Time<Fixed>>().timestep();
    app.insert_resource(TimeUpdateStrategy::ManualDuration(step * TICKS_PER_UPDATE));
    for _ in 0..total / TICKS_PER_UPDATE {
        app.update();
        peak = peak.max(len(&app));
        if cleanup {
            // At most two retained generations, each spanning four fixed steps.
            assert!(peak <= 2 * TICKS_PER_UPDATE as usize);
        }
    }
    let drive = app.world().resource::<Drive>();
    let expected = if pair_enabled { count } else { 0 };
    assert_eq!(drive.ticks, total);
    assert_eq!((drive.began, drive.ended), (expected, expected));
    assert_eq!((drive.raw_began, drive.raw_ended), (expected, expected));
    assert!(!app.world().resource::<Lane>().contact().overlapping);
    for _ in 0..3 {
        app.update();
    }
    (app, initial, peak)
}

#[test]
fn unregistered_rapier_buffers_retain_all_ten_thousand_crossings() {
    let (app, _, peak) = crossings(CROSSINGS, true, false);
    let retained = app
        .world()
        .resource::<Messages<physics3d::CollisionEvent>>()
        .len();
    assert_eq!(peak, 2 * CROSSINGS as usize);
    assert_eq!(retained, peak);
}

#[test]
fn registered_rapier_buffers_release_all_ten_thousand_crossings() {
    let (app, initial, peak) = crossings(CROSSINGS, true, true);
    assert!(peak > initial);
    assert_eq!(
        app.world()
            .resource::<Messages<physics3d::CollisionEvent>>()
            .len(),
        initial
    );
}

#[test]
fn disabling_the_kinematic_static_pair_prevents_both_edges() {
    let (_, _, peak) = crossings(2, false, true);
    assert_eq!(peak, 0);
}

#[test]
fn restoring_an_overlap_suppresses_entry_but_preserves_exit() {
    let mut app = headless(0, true, true);
    {
        let mut lane = app.world_mut().resource_mut::<Lane>();
        lane.seed_overlap_on_next_tick();
        assert!(!lane.queue_step(1));
    }
    advance(&mut app, 1);
    let current = |app: &App| app.world().resource::<Lane>().contact();
    assert_eq!(
        current(&app),
        Contact {
            overlapping: true,
            ..default()
        }
    );
    advance(&mut app, 4);
    assert_eq!(
        current(&app),
        Contact {
            overlapping: true,
            ..default()
        }
    );

    let mut exits = 0;
    for _ in 0..10 {
        assert!(app.world_mut().resource_mut::<Lane>().queue_step(1));
        advance(&mut app, 1);
        let contact = current(&app);
        assert!(!contact.began);
        exits += u32::from(contact.ended);
    }
    assert_eq!(exits, 1);
    assert_eq!(current(&app), Contact::default());
}

#[test]
fn accepted_directions_are_single_steps_clamped_at_both_ends() {
    for sign in [-1, 1] {
        let start = sign * (LIMIT_MM - STEP_MM);
        let mut app = headless(start, true, true);
        let mut lane = app.world_mut().resource_mut::<Lane>();
        assert!(!lane.queue_step(2));
        assert!(lane.queue_step(sign));
        assert!(!lane.queue_step(-sign));
        advance(&mut app, 1);
        assert_eq!(app.world().resource::<Lane>().x_mm(), sign * LIMIT_MM);

        assert!(app.world_mut().resource_mut::<Lane>().queue_step(sign));
        advance(&mut app, 1);
        assert_eq!(app.world().resource::<Lane>().x_mm(), sign * LIMIT_MM);

        assert!(app.world_mut().resource_mut::<Lane>().queue_step(-sign));
        advance(&mut app, 1);
        let lane = app.world().resource::<Lane>();
        assert_eq!(lane.x_mm(), start);
        let body = app.world().get::<Transform>(lane.body).unwrap();
        assert!((body.translation.x - metres(start)).abs() < 1e-6);
    }
}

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
