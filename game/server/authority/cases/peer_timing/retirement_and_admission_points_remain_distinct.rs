#[test]
fn retirement_and_admission_points_remain_distinct() {
    let first = checked_reading(&active(), clock()).unwrap();
    let mut sample = active();
    sample.now_seconds = 3.0;
    let second = checked_reading(&sample, clock()).unwrap();
    assert_ne!(first.point, second.point);
    assert_eq!(first.clock, second.clock);
}
