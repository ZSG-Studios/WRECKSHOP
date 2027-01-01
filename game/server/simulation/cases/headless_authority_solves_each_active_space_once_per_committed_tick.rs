#[test]
fn headless_authority_solves_each_active_space_once_per_committed_tick() {
    let mut app = headless_app();
    #[cfg(all(windows, debug_assertions))]
    {
        let hz = crate::shared::diagnostics::windows_qpc_frequency().unwrap();
        app.insert_resource(PreApplyClock(hz)).add_systems(
            FixedPostUpdate,
            (move |trace: Res<Trace>, mut previous_end: Local<i64>| {
                let (sample, frequency) = trace.records().back().unwrap().pre_apply_qpc.unwrap();
                let end = crate::shared::diagnostics::h11_qpc().unwrap();
                assert_eq!(frequency, hz);
                assert!(*previous_end <= sample && sample <= end);
                *previous_end = end;
            })
            .after(RecordTick),
        );
    }
    app.add_systems(FixedPreUpdate, check_pre_step)
        .add_systems(FixedPostUpdate, observe_solve.after(RecordTick))
        .add_systems(FixedLast, observe_fixed_last);
    let a = app
        .world_mut()
        .spawn((
            Probe2d,
            p2::RigidBody::Dynamic,
            p2::Collider::ball(0.025),
            p2::Velocity::linear(Vec2::new(0.6, 0.0)),
            p2::GravityScale(0.0),
            Transform::from_xyz(0.0, 20.0, 0.0),
        ))
        .id();
    let b = app
        .world_mut()
        .spawn((
            Probe3d,
            p3::RigidBody::Dynamic,
            p3::Collider::ball(0.025),
            p3::Velocity::linear(Vec3::new(0.6, 0.0, 0.0)),
            p3::GravityScale(0.0),
            Transform::from_xyz(0.0, 20.0, 0.0),
        ))
        .id();
    app.finish();
    app.cleanup();
    let timeline_origin = app.world().resource::<LocalTimeline>().tick().0;
    app.insert_resource(StepCounts {
        timeline_origin,
        visits: 0,
        solves_2d: 0,
        solves_3d: 0,
    });
    assert_eq!(TICK_HZ, 60);
    assert_eq!(TICK_DURATION, PERIOD);

    let update = |app: &mut App, elapsed, completed, debt, overstep_ns| {
        app.insert_resource(TimeUpdateStrategy::ManualDuration(elapsed));
        app.update();
        let world = app.world();
        let fixed = world.resource::<Time<Fixed>>();
        assert_eq!(fixed.timestep(), PERIOD);
        assert_eq!(
            fixed.overstep(),
            Duration::from_nanos(overstep_ns),
            "after {elapsed:?}"
        );
        assert_eq!(world.resource::<TickDuration>().0, PERIOD);
        let counts = world.resource::<StepCounts>();
        assert_eq!(
            (counts.visits, counts.solves_2d, counts.solves_3d),
            (completed, completed, completed)
        );
        let timeline = world.resource::<LocalTimeline>().tick().0;
        assert_eq!(
            u64::from(timeline.wrapping_sub(counts.timeline_origin)),
            completed
        );
        let tick = world.resource::<Tick>();
        assert_eq!((tick.committed(), tick.outstanding()), (completed, debt));
        let trace = world.resource::<Trace>();
        assert_eq!(trace.dropped(), 0);
        assert_eq!(trace.records().len() as u64, completed);
        for entity in [a, b] {
            let position = world.get::<Transform>(entity).unwrap().translation.x;
            assert!((position - completed as f32 * METRES_PER_SOLVE).abs() < 1e-5);
        }
    };
    update(&mut app, Duration::ZERO, 0, 0, 0);
    // The authority's clock origin is the first Open update.
    app.world_mut()
        .resource_mut::<NextState<SessionState>>()
        .set(SessionState::Open);
    update(&mut app, Duration::ZERO, 0, 0, 0);
    update(&mut app, Duration::from_millis(7), 0, 0, 7_000_000);
    update(&mut app, Duration::from_nanos(9_666_667), 1, 0, 0);
    update(&mut app, Duration::from_millis(200), 9, 4, 0);
    update(&mut app, Duration::ZERO, 13, 0, 0);
    update(&mut app, Duration::ZERO, 13, 0, 0);
    update(&mut app, Duration::ZERO, 13, 0, 0);

    // From this phase, another second owes exactly sixty ticks.
    update(&mut app, Duration::from_secs(1), 21, 52, 0);
    app.init_resource::<SoloClock>();
    app.world_mut().resource_mut::<SoloClock>().set_paused(true);
    update(&mut app, Duration::ZERO, 21, 52, 0);
    update(&mut app, Duration::from_millis(600), 21, 52, 0);
    app.world_mut()
        .resource_mut::<SoloClock>()
        .set_paused(false);
    update(&mut app, Duration::from_millis(400), 29, 44, 0);
    for (completed, debt) in [(37, 36), (45, 28), (53, 20), (61, 12), (69, 4), (73, 0)] {
        update(&mut app, Duration::ZERO, completed, debt, 0);
    }
    app.world_mut()
        .resource_mut::<NextState<SessionState>>()
        .set(SessionState::Closed);
    update(&mut app, Duration::from_millis(200), 73, 0, 0);
}
