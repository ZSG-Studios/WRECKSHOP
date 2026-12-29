#[test]
fn incomplete_prefix_does_not_imply_loaded() {
    let mut attempt = adapter_timing::Attempt::default();
    attempt.begin(2);
    attempt.accepted();
    assert!(attempt.first_observation());
    assert!(!attempt.first_observation());
    // This state only gates observation count; it contains no Ready/Loaded flag.
    assert!(attempt.matches(2));
    assert!(!attempt.matches(1));
}
