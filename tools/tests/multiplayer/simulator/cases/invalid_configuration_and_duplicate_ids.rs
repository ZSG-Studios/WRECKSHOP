#[test]
fn invalid_configuration_and_duplicate_ids() {
    assert_eq!(schedule(ConfigV1 { seed: 0, ..BASELINE }, &[0]), Err(Error::InvalidSeed));
    assert_eq!(schedule(ConfigV1 { jitter_ticks: u32::MAX, ..BASELINE }, &[0]), Err(Error::InvalidDelay));
    assert_eq!(schedule(ConfigV1 { duplicate_per_10000: 10_001, ..BASELINE }, &[0]), Err(Error::InvalidRate));
    assert_eq!(schedule(BASELINE, &[8, 8]), Err(Error::DuplicateEventId));
}
