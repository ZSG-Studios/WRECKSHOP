#[test]
fn a_slow_start_report_cannot_fail_a_good_start() {
    let signals = Signals::default();
    let identity = WorkerIdentity {
        incarnation: 29,
        pid: 789,
    };
    let deadline = Instant::now() + Duration::from_secs(2);
    let announced = std::cell::Cell::new(false);
    let published = signals.announce(
        identity,
        deadline,
        |ready_at| {
            assert!(ready_at < deadline);
            announced.set(true);
        },
        || {
            // Stands in for an error stream that nobody reads until too late.
            assert!(announced.get(), "the report came before the worker was ready");
            assert_eq!(
                signals.incarnation.load(Ordering::SeqCst),
                identity.incarnation
            );
            while Instant::now() < deadline {
                thread::sleep(POLL_INTERVAL);
            }
        },
    );
    assert!(published.is_ok());
    assert_eq!(signals.pid.load(Ordering::SeqCst), identity.pid);

    // A start that is really late stays unpublished and is still reported.
    let signals = Signals::default();
    let reported = std::cell::Cell::new(false);
    let refused = signals.announce(
        identity,
        Instant::now(),
        |_| panic!("a late worker was announced"),
        || reported.set(true),
    );
    assert!(matches!(refused, Err(Failure::StartupTimeout)));
    assert!(reported.get());
    assert_eq!(signals.incarnation.load(Ordering::SeqCst), 0);
}
