#[test]
fn deadline_equality_is_not_before() {
    let mut sample = active();
    sample.now_seconds = sample.deadline_seconds;
    let reading = checked_reading(&sample, clock()).unwrap();
    assert!(!(reading.point < reading.deadline));
}
