#[test]
fn correlation_and_expiry() {
    assert!(pending().host(&SEND).is_err());
    reject_mismatched_replies();
    let mut session = pending();
    assert!(!session.expire(2, 6));
    assert!(session.expire(2, 5));
    let current = send_after_expiry(&mut session);
    session.worker(&current).unwrap();
    assert!(session.worker(&current).is_err());
    let mut late = pending();
    assert!(late.expire(2, 5));
    assert!(late.worker(&RECEIVE).is_err());
    let mut failed = faulted();
    assert!(failed.host(&SEND).is_err());
}
