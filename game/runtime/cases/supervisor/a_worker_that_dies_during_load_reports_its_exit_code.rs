#[test]
fn a_worker_that_dies_during_load_reports_its_exit_code() {
    // This harness refuses `--live` and exits with an error, so the original
    // child dies before it answers the hello.
    let mut supervisor = Supervisor::start(held_config()).unwrap();
    let until = Instant::now() + Duration::from_secs(30);
    let lost = loop {
        assert!(Instant::now() < until, "the lost worker was not reported");
        if let Some(event) = supervisor.poll_telemetry() {
            break event;
        }
        thread::sleep(POLL_INTERVAL);
    };
    assert!(
        matches!(
            lost,
            Telemetry::Lost {
                pid: Some(_),
                reason: Failure::Exited(Some(code)),
                ..
            } if code != 0
        ),
        "{lost:?}"
    );
}
