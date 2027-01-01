#[test]
fn a_requested_stop_without_a_child_is_clean() {
    // The first loss leaves a restart delay. The fourth leaves no restarts.
    for (losses, disabled) in [(1, false), (4, true)] {
        let mut config = held_config();
        // The current executable is a file, so it cannot contain a worker.
        config.worker = config.worker.join("wreckshop-missing-worker");
        let mut supervisor = Supervisor::start(config).unwrap();
        let until = Instant::now() + Duration::from_secs(30);
        let mut lost = 0;
        let mut ended = false;
        while lost < losses || ended != disabled {
            assert!(Instant::now() < until, "{lost} losses, disabled: {ended}");
            match supervisor.poll_telemetry() {
                Some(Telemetry::Lost {
                    pid: None,
                    reason: Failure::Launch(_),
                    ..
                }) => lost += 1,
                Some(Telemetry::Disabled) => ended = true,
                Some(other) => panic!("unexpected {other:?}"),
                None => thread::sleep(POLL_INTERVAL),
            }
        }
        // Nothing has asked for a stop yet, so none can be complete.
        thread::sleep(POLL_INTERVAL * 4);
        assert_eq!(supervisor.shutdown_complete(), None);

        supervisor.request_shutdown();
        while supervisor.shutdown_complete().is_none() {
            assert!(Instant::now() < until, "the stop did not finish");
            thread::sleep(POLL_INTERVAL);
        }
        assert_eq!(supervisor.shutdown_complete(), Some(true));
    }
}
