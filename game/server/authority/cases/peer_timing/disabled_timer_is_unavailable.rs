#[test]
fn disabled_timer_is_unavailable() {
    let mut value = sample();
    value.timeout_seconds = 0;
    assert!(!valid_timeout(&value));
}
