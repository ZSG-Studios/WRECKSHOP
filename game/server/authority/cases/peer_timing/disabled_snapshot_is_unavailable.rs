#[test]
fn disabled_snapshot_is_unavailable() {
    let mut sample = active();
    sample.timeout_seconds = 0;
    assert!(checked_reading(&sample, clock()).is_none());
}
