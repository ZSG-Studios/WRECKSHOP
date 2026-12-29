#[test]
fn setup_and_unavailable_motion_remain_distinct() {
    let take = InputIntent {
        sequence: 1,
        action: Action::Take,
        ..right()
    };
    #[cfg(feature = "client")]
    let setup = GameplayInput::setup(take);
    #[cfg(not(feature = "client"))]
    let setup = GameplayInput::Setup(take);
    assert!(matches!(setup, GameplayInput::Setup(value) if value == take));
    assert_eq!(setup.route(), None);
    let missing = motion(
        AppendKind::Original,
        TrialCarrier::EvidenceUnavailable(right()),
    );
    assert!(
        matches!(missing, GameplayInput::Motion(AppendKind::Original, TrialCarrier::EvidenceUnavailable(value)) if value == right())
    );
}
