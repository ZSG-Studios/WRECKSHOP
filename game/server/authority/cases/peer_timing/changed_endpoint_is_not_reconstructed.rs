#[test]
fn changed_endpoint_is_not_reconstructed() {
    let mut sample = active();
    sample.now_seconds = f64::from_bits(sample.deadline_seconds.to_bits() - 1);
    let reading = checked_reading(&sample, clock()).unwrap();
    assert_eq!(reading.point, sample.now_seconds.to_bits());
    assert_ne!(reading.point, reading.deadline);
}
