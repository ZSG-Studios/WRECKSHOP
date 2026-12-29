#[test]
fn protocol_diagnostic_keeps_eight_attempt_bound() {
    let ledger = IssuedAttempts::default();
    for player in 1..=2 {
        for ordinal in 1..=4 {
            assert!(ledger.record(
                player * 10 + u64::from(ordinal),
                player,
                ordinal,
                &format!("id-{player}-{ordinal}")
            ));
        }
    }
    assert!(!ledger.record(99, 1, 1, "ninth"));
}
