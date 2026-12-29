#[test]
fn protocol_diagnostic_association_is_exact_and_once() {
    let ledger = IssuedAttempts::default();
    assert!(ledger.record(11, 2, 1, "public-candidate"));
    assert_eq!(ledger.refuse(12, 2), None);
    assert_eq!(ledger.refuse(11, 1), None);
    assert_eq!(ledger.refuse(11, 2).as_deref(), Some("public-candidate"));
    assert_eq!(ledger.refuse(11, 2), None);
}
