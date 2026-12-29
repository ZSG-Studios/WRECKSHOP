#[test]
fn exact_idle_ten_seconds() {
    assert_eq!(native_idle_millis(12.0, 2.0), Some(10000));
}
