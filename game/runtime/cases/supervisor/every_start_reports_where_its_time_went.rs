#[test]
fn every_start_reports_where_its_time_went() {
    if std::env::var_os(HELD_CHILD).is_some() {
        // This process plays the Host. Its worker is this harness, which
        // refuses `--live` and exits before it is ready.
        let mut supervisor = Supervisor::start(held_config()).unwrap();
        let until = Instant::now() + Duration::from_secs(30);
        while supervisor.poll_telemetry().is_none() {
            assert!(Instant::now() < until, "the lost worker was not reported");
            thread::sleep(POLL_INTERVAL);
        }
        std::process::exit(0);
    }

    let started = Instant::now();
    let at = |nanoseconds| started + Duration::from_nanos(nanoseconds);
    let (spawned, ready, loaded) = (Some(at(200)), Some(at(700)), Some(at(1_500)));
    assert_eq!(
        start_report(4, Some(7), started, [spawned, ready, loaded], at(1_500)),
        "worker_start incarnation=4 pid=7 spawn_ns=200 handshake_ns=500 load_ns=800 total_ns=1500"
    );
    assert_eq!(
        start_report(4, Some(7), started, [spawned, None, None], at(9_000)),
        "worker_start incarnation=4 pid=7 spawn_ns=200 handshake_ns=unset load_ns=unset total_ns=9000"
    );
    assert_eq!(
        start_report(4, None, started, [None; 3], at(100)),
        "worker_start incarnation=4 pid=unset spawn_ns=unset handshake_ns=unset load_ns=unset total_ns=100"
    );

    let host = held_command("every_start_reports_where_its_time_went")
        .stderr(Stdio::piped())
        .output()
        .unwrap();
    let errors = String::from_utf8_lossy(&host.stderr);
    assert!(host.status.success(), "{errors}");
    assert!(
        errors.lines().any(|line| {
            line.starts_with("worker_start incarnation=1 pid=")
                && line.contains(" handshake_ns=unset load_ns=unset total_ns=")
        }),
        "{errors}"
    );
}
