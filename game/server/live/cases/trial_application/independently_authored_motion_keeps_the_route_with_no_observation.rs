#[test]
fn independently_authored_motion_keeps_the_route_with_no_observation() {
    let mut app = SelectedHost::new(Leg::Zero, T).unwrap();
    let input = intent(Action::Move(1));
    let mut call = None;
    let mut invoke =
        |next: GameplayCall, _: Option<&mut HostLedger>, _: &mut dyn FnMut(AuthorityFact)| {
            assert!(call.replace(next).is_none());
        };
    let pending = app
        .accept(
            GameplayInput::Motion(
                AppendKind::Original,
                TrialCarrier::EvidenceUnavailable(input),
            ),
            context(),
            arrival,
            &mut |_| {},
            &mut invoke,
        )
        .unwrap();
    assert!(matches!(
        app.source_slot(pending, T, || None, &mut |_| {}, &mut invoke),
        SourceResultAtSlot::Retained
    ));
    app.release_due(T, || None, &mut |_| {}, &mut invoke);
    let actual = call.unwrap();
    assert_eq!(actual.ordinary().input, input);
    assert!(matches!(
        app.collect(&actual, T, None, None),
        Some(AuthorityFact::GameplayTrialCollected(_))
    ));
    assert!(app.finish(T + 57, |_, _, _| {}).is_err());
}
