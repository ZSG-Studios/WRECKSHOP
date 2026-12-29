#[test]
fn identity_and_empty() {
    let result = schedule(BASELINE, &[9, 4]).unwrap();
    assert_eq!(result.decisions.len(), 2);
    assert_eq!(result.deliveries.iter().map(|row| (row.id, row.delivery_tick, row.copy))
        .collect::<Vec<_>>(), [(9, 0, 0), (4, 1, 0)]);
    let empty = schedule(BASELINE, &[]).unwrap();
    assert!(empty.decisions.is_empty() && empty.deliveries.is_empty());
}
