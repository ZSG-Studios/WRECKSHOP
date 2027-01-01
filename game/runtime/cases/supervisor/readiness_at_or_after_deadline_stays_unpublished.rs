#[test]
fn readiness_at_or_after_deadline_stays_unpublished() {
    let signals = Signals::default();
    let identity = WorkerIdentity {
        incarnation: 23,
        pid: 456,
    };
    let before = Instant::now();
    let step = Duration::from_millis(1);
    let deadline = before + step;

    for late in [deadline, deadline + step] {
        assert!(matches!(
            signals.publish_ready(identity, late, deadline),
            Err(Failure::StartupTimeout)
        ));
        assert_eq!(signals.pid.load(Ordering::SeqCst), 0);
        assert_eq!(signals.incarnation.load(Ordering::SeqCst), 0);
    }
    signals.publish_ready(identity, before, deadline).unwrap();
    assert_eq!(signals.pid.load(Ordering::SeqCst), identity.pid);
    assert_eq!(
        signals.incarnation.load(Ordering::SeqCst),
        identity.incarnation
    );
}
