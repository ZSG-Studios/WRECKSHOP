#[test]
fn rewritten_deadline_is_refused() {
    let mut value = sample();
    value.deadline_seconds = f64::from_bits(value.deadline_seconds.to_bits() + 1);
    assert!(!valid_timeout(&value));
}
