#[test]
fn setup_invokes_the_ordinary_callback_once_without_trial_observation() {
    let mut app = SelectedHost::new(Leg::Zero, T).unwrap();
    let mut received = None;
    let setup = intent(Action::Take);
    assert!(
        app.accept(
            GameplayInput::Setup(setup),
            context(),
            || panic!("setup has no motion arrival"),
            &mut |_| panic!("setup has no trial fact"),
            &mut |call, ledger, _| {
                assert!(ledger.is_none());
                assert!(received.replace(call).is_none());
            },
        )
        .is_none()
    );
    let call = received.unwrap();
    assert_eq!(call.ordinary().input, setup);
    assert!(call.ordinary().reliable);
    assert!(app.collect(&call, T, None, None).is_none());
}
