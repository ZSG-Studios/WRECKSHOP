use super::simulator::{schedule, ConfigV1, Error, BASELINE, SEEDED};

#[test]
fn identity_and_empty() {
    let result = schedule(BASELINE, &[9, 4]).unwrap();
    assert_eq!(result.decisions.len(), 2);
    assert_eq!(result.deliveries.iter().map(|row| (row.id, row.delivery_tick, row.copy))
        .collect::<Vec<_>>(), [(9, 0, 0), (4, 1, 0)]);
    let empty = schedule(BASELINE, &[]).unwrap();
    assert!(empty.decisions.is_empty() && empty.deliveries.is_empty());
}

#[test]
fn fixed_seed_and_tie_order() {
    let result = schedule(SEEDED, &[0, 1, 2, 3, 4]).unwrap();
    assert_eq!(result, schedule(SEEDED, &[0, 1, 2, 3, 4]).unwrap());
    assert_eq!(result.decisions.iter().filter(|row| row.due.is_none())
        .map(|row| row.id).collect::<Vec<_>>(), [2]);
    assert_eq!(result.deliveries.iter().map(|row| (row.id, row.delivery_tick, row.copy))
        .collect::<Vec<_>>(), [(1, 5, 0), (3, 5, 0), (1, 6, 1), (0, 7, 0), (0, 8, 1), (4, 13, 0)]);
}

#[test]
fn total_loss_leaves_decisions_and_no_deliveries() {
    let result = schedule(ConfigV1 { loss_per_10000: 10_000, ..SEEDED }, &[9, 4]).unwrap();
    assert!(result.deliveries.is_empty());
    assert_eq!(result.decisions.len(), 2);
    assert!(result.decisions.iter().all(|row| row.due.is_none()));
}

#[test]
fn invalid_configuration_and_duplicate_ids() {
    assert_eq!(schedule(ConfigV1 { seed: 0, ..BASELINE }, &[0]), Err(Error::InvalidSeed));
    assert_eq!(schedule(ConfigV1 { jitter_ticks: u32::MAX, ..BASELINE }, &[0]), Err(Error::InvalidDelay));
    assert_eq!(schedule(ConfigV1 { duplicate_per_10000: 10_001, ..BASELINE }, &[0]), Err(Error::InvalidRate));
    assert_eq!(schedule(BASELINE, &[8, 8]), Err(Error::DuplicateEventId));
}
