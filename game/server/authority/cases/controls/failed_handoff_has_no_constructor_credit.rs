#[test]
fn failed_handoff_has_no_constructor_credit() {
    let mut attempt = adapter_timing::Attempt::default();
    attempt.begin(2);
    // Do not call accepted when the original start returns Err.
    assert_eq!(attempt.disposal(), None);
    assert!(attempt.matches(2));
}
