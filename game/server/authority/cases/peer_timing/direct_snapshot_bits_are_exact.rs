#[test]
fn direct_snapshot_bits_are_exact() {
    let sample = active();
    let reading = checked_reading(&sample, clock()).unwrap();
    assert_eq!(reading.deadline, sample.deadline_seconds.to_bits());
    assert_eq!(reading.point, sample.now_seconds.to_bits());
}
