#[test]
fn startup_probe_captures_zero_fence_and_first_solve() {
    let mut unarmed = server_app();
    unarmed.finish();
    unarmed.cleanup();
    unarmed.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO));
    unarmed.update();
    assert!(!unarmed.world().contains_resource::<SolverProbe>());
    let absent = probe_pair(unarmed.world());
    assert!(absent.two_d.is_none() && absent.three_d.is_none());
    crate::server::simulation::solve_probe::assert_unarmed_probe_absent(unarmed.world_mut());

    let mut app = server_app();
    // This fixture installs the ordinary observer. The worker and publisher
    // are outside this probe test, but the empty exchange stream is required.
    app.add_message::<WorkerResult>().configure_sets(
        FixedUpdate,
        Exchange.after(Phase::Prepare).before(Phase::Decide),
    );
    install(&mut app);
    app.finish();
    app.cleanup();

    let mut run = Run::default();
    timed_update(&mut app, &mut run, Duration::ZERO, 0);
    let startup_two = run
        .probes_after
        .two_d
        .expect("2D probe initialized at startup");
    let startup_three = run
        .probes_after
        .three_d
        .expect("3D probe initialized at startup");
    assert_ne!(startup_two.probe_entity, startup_three.probe_entity);
    assert_eq!((startup_two.x_metres, startup_three.x_metres), (0.0, 0.0));
    assert_eq!(
        (
            startup_two.last_reported_substeps,
            startup_three.last_reported_substeps
        ),
        (0, 0)
    );
    let timeline = app.world().resource::<LocalTimeline>().tick().0;

    app.world_mut()
        .resource_mut::<NextState<SessionState>>()
        .set(SessionState::Open);
    timed_update(&mut app, &mut run, Duration::ZERO, 0);
    let opened = app.world().resource::<DriverWitness>().0.unwrap();
    assert_eq!(opened.phase, SessionState::Open);
    assert_eq!(opened.admitted_visits, 0);
    let origin = opened.origin.expect("first Open clock origin");
    assert_eq!(opened.sampled_elapsed, Some(origin));
    assert_eq!(app.world().resource::<Tick>().committed(), 0);

    timed_update(&mut app, &mut run, Duration::from_millis(7), 0);
    let first_fence = app.world().resource::<DriverWitness>().0.unwrap();
    assert_eq!(first_fence.phase, SessionState::Open);
    assert_eq!(first_fence.origin, Some(origin));
    assert_eq!(
        first_fence.sampled_elapsed,
        Some(origin + Duration::from_millis(7))
    );
    assert_eq!(first_fence.admitted_visits, 0);
    assert_eq!(app.world().resource::<Tick>().committed(), 0);
    assert_eq!(app.world().resource::<LocalTimeline>().tick().0, timeline);
    for (initial, before, after) in [
        (
            startup_two,
            run.probes_before.two_d.unwrap(),
            run.probes_after.two_d.unwrap(),
        ),
        (
            startup_three,
            run.probes_before.three_d.unwrap(),
            run.probes_after.three_d.unwrap(),
        ),
    ] {
        same_pose(initial, before);
        same_pose(before, after);
        assert_eq!(after.last_reported_substeps, 0);
    }

    timed_update(&mut app, &mut run, Duration::from_nanos(9_666_667), 1);
    assert_eq!(app.world().resource::<Tick>().committed(), 1);
    let visit = app.world().resource::<Boundaries>().fixed_phases[0];
    assert_eq!(visit.tick, Some(1));
    assert_eq!(visit.timeline_tick, Some(timeline.wrapping_add(1)));
    let b2 = visit.probes.before_2d.unwrap();
    let a2 = visit.probes.after_2d.unwrap();
    let b3 = visit.probes.before_3d.unwrap();
    let a3 = visit.probes.after_3d.unwrap();
    let ordered = [b2, a2, b3, a3].map(|point| point.offset_ns.unwrap());
    assert!(ordered.windows(2).all(|pair| pair[0] <= pair[1]));
    for (before_update, before, after, after_update) in [
        (
            run.probes_before.two_d.unwrap(),
            b2.sample,
            a2.sample,
            run.probes_after.two_d.unwrap(),
        ),
        (
            run.probes_before.three_d.unwrap(),
            b3.sample,
            a3.sample,
            run.probes_after.three_d.unwrap(),
        ),
    ] {
        same_pose(before_update, before);
        same_body(before, after);
        assert!((after.x_metres - before.x_metres - 0.010).abs() <= 0.001);
        assert_eq!(after.last_reported_substeps, 1);
        same_pose(after, after_update);
    }
}
