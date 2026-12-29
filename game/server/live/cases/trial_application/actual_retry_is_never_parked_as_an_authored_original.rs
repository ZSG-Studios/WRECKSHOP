#[test]
fn actual_retry_is_never_parked_as_an_authored_original() {
    let mut app = SelectedHost::new(Leg::Impaired, T).unwrap();
    let input = intent(Action::Move(1));
    let mut ledger = SourceLedger::new();
    let source = ledger.form_result(0, input, T).unwrap();
    let original = ledger.begin(input, Some(source), AppendKind::Original);
    let retry = ledger.begin(input, Some(source), AppendKind::Retry);
    assert_ne!(
        original.pair().unwrap().occurrence,
        retry.pair().unwrap().occurrence
    );
    let expected = retry.pair();
    let count = Cell::new(0);
    assert!(
        app.accept(
            GameplayInput::Motion(AppendKind::Retry, retry),
            context(),
            arrival,
            &mut |_| {},
            &mut |call, ledger, _| {
                assert!(ledger.is_none());
                let Value::Immediate(raw) = &call.0 else {
                    panic!("retry must use its ordinary route")
                };
                assert_eq!(raw.ordinary_value().carrier.pair(), expected);
                assert_eq!(call.ordinary().input, input);
                count.set(count.get() + 1);
            },
        )
        .is_none()
    );
    assert_eq!(count.get(), 1);
}
