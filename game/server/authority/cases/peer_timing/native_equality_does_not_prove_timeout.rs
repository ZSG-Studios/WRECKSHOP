#[test]
fn native_equality_does_not_prove_timeout() {
    let mut value = sample();
    value.now_seconds = value.deadline_seconds;
    assert!(!valid_timeout(&value));
}
