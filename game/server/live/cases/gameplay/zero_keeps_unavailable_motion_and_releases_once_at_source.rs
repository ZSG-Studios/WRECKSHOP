#[test]
fn zero_keeps_unavailable_motion_and_releases_once_at_source() {
    let mut selected = selected(Leg::Zero);
    let mut inputs = Messages::default();
    inputs.write(decoded(
        GameplayInput::Motion(
            AppendKind::Original,
            TrialCarrier::EvidenceUnavailable(input(0)),
        ),
        false,
    ));
    selected.apply(&mut inputs, T - 1, T - 2, |_| None, |_| {});
    assert!(selected.pop().is_none());
    selected.apply(&mut inputs, T, T - 1, |_| panic!(), |_| {});
    let call = selected.pop().unwrap();
    assert_eq!(call.ordinary().input, input(0));
    assert!(matches!(
        selected.collected(&call, T, None),
        AuthorityFact::GameplayTrialCollected(_)
    ));
    assert!(selected.pop().is_none());
    assert!(selected.finish(T + 57, |_, _, _| panic!()).is_err());
}
