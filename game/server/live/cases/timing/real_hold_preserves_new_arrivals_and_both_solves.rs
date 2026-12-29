#[test]
fn real_hold_preserves_new_arrivals_and_both_solves() {
    let mut app = server_app();
    app.add_message::<WorkerResult>().configure_sets(
        FixedUpdate,
        Exchange.after(Phase::Prepare).before(Phase::Decide),
    );
    install(&mut app);
    app.finish();
    app.cleanup();
    let mut run = Run::h11(1);
    app.update();
    app.world_mut()
        .resource_mut::<NextState<SessionState>>()
        .set(SessionState::Open);
    let mut held = false;
    let mut previous_due = 0;
    let mut entered = false;
    let deadline = Instant::now() + Duration::from_secs(10);
    loop {
        assert!(Instant::now() < deadline, "fixture did not drain");
        run.begin(&mut app, Instant::now());
        app.update();
        run.observe_return(app.world());
        run.restore_h11(&mut app);
        let world = app.world();
        let tick = world.resource::<Tick>();
        let d = world.resource::<DriverWitness>().0.unwrap();
        let due = tick.committed() + tick.outstanding();
        let elapsed = d.sampled_elapsed.unwrap() - d.origin.unwrap();
        assert_eq!(u128::from(due), elapsed.as_nanos() * 60 / 1_000_000_000);
        let count = tick.committed() - run.committed_before;
        assert_eq!(count, (due - run.committed_before).min(8));
        let b = world.resource::<Boundaries>();
        assert_eq!(b.fixed_started, count as usize);
        assert_eq!(b.fixed_finished, count as usize);
        assert_eq!(
            world
                .resource::<LocalTimeline>()
                .tick()
                .0
                .wrapping_sub(run.timeline_before),
            count as u32
        );
        for (index, step) in b.fixed_phases[..count as usize].iter().enumerate() {
            assert_eq!(step.tick, Some(run.committed_before + index as u64 + 1));
            for (first, last) in [
                (step.probes.before_2d, step.probes.after_2d),
                (step.probes.before_3d, step.probes.after_3d),
            ] {
                let before = first.unwrap().sample;
                let after = last.unwrap().sample;
                assert_eq!(after.last_reported_substeps, 1);
                assert!((after.x_metres - before.x_metres - 0.010).abs() <= 0.001);
            }
        }
        if let Some(h) = run.hold {
            assert!(!held);
            assert!(h.resumed.duration_since(h.began) >= Duration::from_secs(1));
            assert_eq!(
                world.resource::<Time<Real>>().last_update(),
                Some(h.anchor + Duration::from_secs(1))
            );
            assert_eq!(
                (previous_due, due, count, tick.outstanding()),
                (60, 120, 8, 52)
            );
            held = true;
            // Local control only: guarantee a new arrival during repayment.
            std::thread::sleep(Duration::from_millis(20));
        } else if held {
            assert!(matches!(
                world.resource::<TimeUpdateStrategy>(),
                TimeUpdateStrategy::Automatic
            ));
            if !entered {
                assert!(due > 120);
                entered = true;
            }
            if tick.outstanding() == 0 {
                break;
            }
        }
        previous_due = due;
        std::thread::sleep(Duration::from_millis(2));
    }
}
