#[test]
fn identical_unwitnessed_retry_is_immediate_and_original_uses_slot() {
    let mut game = selected(Leg::Zero);
    let mut inputs = Messages::default();
    for kind in [AppendKind::Original, AppendKind::Retry] {
        inputs.write(decoded(
            GameplayInput::Motion(kind, TrialCarrier::EvidenceUnavailable(input(0))),
            false,
        ));
    }
    game.apply(&mut inputs, T - 1, T - 2, |_| None, |_| {});
    assert_eq!(game.pop().unwrap().ordinary().input, input(0));
    assert!(game.pop().is_none());
    game.apply(&mut inputs, T, T - 1, |_| panic!(), |_| {});
    assert_eq!(game.pop().unwrap().ordinary().input, input(0));
    assert!(game.pop().is_none());
    assert_eq!(game.raw, 2);
    assert!(game.finish(T + 57, |_, _, _| panic!()).is_err());
}
