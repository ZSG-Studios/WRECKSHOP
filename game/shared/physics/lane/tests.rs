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

include!("cases/tests/lane_and_rapier_use_the_expected_sixty_hertz_period.rs");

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
    for update in 1..=total / TICKS_PER_UPDATE {
        app.update();
        let tick = update * TICKS_PER_UPDATE;
        if !pair_enabled || tick.is_multiple_of(TICKS_PER_CROSSING) {
            let traversal = (tick - 1) / TICKS_PER_CROSSING;
            let steps = (tick - 1) % TICKS_PER_CROSSING + 1;
            let direction = if traversal.is_multiple_of(2) { 1 } else { -1 };
            let expected_mm = direction * (-100 + 10 * steps as i32);
            let world = app.world();
            let lane = world.resource::<Lane>();
            assert_eq!(lane.x_mm(), expected_mm, "lane X at tick {tick}");
            let link = world.get::<physics3d::RapierContextEntityLink>(lane.body).unwrap();
            let bodies = world.get::<physics3d::RapierRigidBodySet>(link.0).unwrap();
            let handle = bodies.entity2body().get(&lane.body).unwrap();
            let x_mm = bodies.bodies.get(*handle).unwrap().translation().x * 1_000.0;
            assert!(
                (x_mm - expected_mm as f32).abs() < 0.001,
                "Rapier X at tick {tick}: expected {expected_mm} mm, got {x_mm} mm"
            );
        }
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

include!("cases/tests/unregistered_rapier_buffers_retain_all_ten_thousand_crossings.rs");

include!("cases/tests/registered_rapier_buffers_release_all_ten_thousand_crossings.rs");

include!("cases/tests/disabling_the_kinematic_static_pair_prevents_both_edges.rs");

include!("cases/tests/restoring_an_overlap_suppresses_entry_but_preserves_exit.rs");

include!("cases/tests/accepted_directions_are_single_steps_clamped_at_both_ends.rs");

include!("cases/tests/message_maintenance_clears_each_buffer_in_both_dimensions.rs");

include!("cases/tests/sensor_edges_use_start_pose_before_the_committed_target.rs");
