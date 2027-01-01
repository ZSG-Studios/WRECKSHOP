#[test]
fn adoption_completion_and_disposal_are_distinct() {
    let mut attempt = adapter_timing::Attempt::default();
    attempt.begin(2);
    // Nothing was submitted yet, so there is nothing to dispose of.
    assert_eq!(attempt.disposal(), None);
    attempt.accepted();
    assert!(attempt.first_observation());
    assert_eq!(attempt.disposal(), Some(2));
    assert_eq!(attempt.disposal(), None);
    // Disposal does not reopen the observation.
    assert!(!attempt.first_observation());
}
