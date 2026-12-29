#[test]
fn invalid_idle_is_missing() {
    assert_eq!(native_idle_millis(f64::NAN, 1.0), None);
    assert_eq!(native_idle_millis(1.0, 2.0), None);
    assert_eq!(native_idle_millis(0.0, 0.0), Some(0));
}
