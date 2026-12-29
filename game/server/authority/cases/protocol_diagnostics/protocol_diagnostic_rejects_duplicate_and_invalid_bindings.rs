#[test]
fn protocol_diagnostic_rejects_duplicate_and_invalid_bindings() {
    let ledger = IssuedAttempts::default();
    assert!(!ledger.record(0, 2, 1, "ok"));
    assert!(!ledger.record(1, 2, 1, "../private"));
    assert!(!ledger.record(1, 3, 1, "ok"));
    assert!(ledger.record(1, 2, 1, "one"));
    assert!(!ledger.record(1, 1, 1, "two"));
    assert!(!ledger.record(2, 2, 1, "two"));
    assert!(!ledger.record(2, 1, 1, "one"));
}
