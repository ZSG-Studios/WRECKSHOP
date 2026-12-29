#[test]
fn fixed_seed_and_tie_order() {
    let result = schedule(SEEDED, &[0, 1, 2, 3, 4]).unwrap();
    assert_eq!(result, schedule(SEEDED, &[0, 1, 2, 3, 4]).unwrap());
    assert_eq!(result.decisions.iter().filter(|row| row.due.is_none())
        .map(|row| row.id).collect::<Vec<_>>(), [2]);
    assert_eq!(result.deliveries.iter().map(|row| (row.id, row.delivery_tick, row.copy))
        .collect::<Vec<_>>(), [(1, 5, 0), (3, 5, 0), (1, 6, 1), (0, 7, 0), (0, 8, 1), (4, 13, 0)]);
}
