#[test]
fn setup_has_one_native_callback_and_no_motion_stamp() {
    let mut selected = selected(Leg::Zero);
    let mut inputs = Messages::default();
    let take = InputIntent {
        action: Action::Take,
        sequence: 1,
        ..input(0)
    };
    inputs.write(decoded(GameplayInput::Setup(take), true));
    selected.apply(&mut inputs, T - 1, T - 2, |_| panic!(), |_| panic!());
    let call = selected.pop().unwrap();
    assert_eq!(call.ordinary().input, take);
    assert!(call.ordinary().reliable);
    assert!(matches!(
        selected.collected(&call, T - 1, None),
        AuthorityFact::HostInputCollected { .. }
    ));
    assert!(selected.pop().is_none());
    assert_eq!((selected.order, selected.raw), (0, 0));
}
