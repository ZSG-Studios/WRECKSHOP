#[test]
fn protocol_diagnostic_does_not_wait_for_issuer_lock() {
    let ledger = IssuedAttempts::default();
    assert!(ledger.record(1, 2, 1, "candidate"));
    let _held = ledger.0.lock().unwrap();
    assert_eq!(ledger.refuse(1, 2), None);
}
