#[test]
fn adoption_completion_and_disposal_are_distinct() {
    assert_ne!(
        RestorationPhase::Adopted,
        RestorationPhase::EffectiveCompletion
    );
    assert_ne!(
        RestorationPhase::NativeSettled,
        RestorationPhase::ReplyHandoff
    );
    let mut attempt = adapter_timing::Attempt::default();
    attempt.begin(2);
    attempt.accepted();
    assert_eq!(attempt.disposal(), Some(2));
    assert_eq!(attempt.disposal(), None);
}
