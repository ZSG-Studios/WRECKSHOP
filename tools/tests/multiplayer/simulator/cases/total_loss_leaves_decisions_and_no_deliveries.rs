#[test]
fn total_loss_leaves_decisions_and_no_deliveries() {
    let result = schedule(ConfigV1 { loss_per_10000: 10_000, ..SEEDED }, &[9, 4]).unwrap();
    assert!(result.deliveries.is_empty());
    assert_eq!(result.decisions.len(), 2);
    assert!(result.decisions.iter().all(|row| row.due.is_none()));
}
