#[test]
fn equal_gameplay_keys_hold_distinct_settlement_sources() {
    let input = intent(Action::Move(1));
    let mut source = SourceLedger::new();
    let root = source.form_result(0, input, T).unwrap();
    let first = source.begin(input, Some(root), AppendKind::Original);
    let second = source.begin(input, Some(root), AppendKind::Retry);
    let first_pair = first.pair();
    let second_pair = second.pair();
    assert!(first_pair.is_some() && second_pair.is_some());
    assert_ne!(first_pair, second_pair);
    let a = GameplayCall(Value::Unscheduled(LocalAction {
        carrier: first,
        context: context(),
    }));
    let b = GameplayCall(Value::Unscheduled(LocalAction {
        carrier: second,
        context: context(),
    }));
    assert_eq!(a.ordinary().input, b.ordinary().input);
    let origin = b.into_settlement_origin();
    let Some(GameplayCall(Value::Unscheduled(retained))) = origin.0 else {
        panic!("actual moved call was not retained");
    };
    assert_eq!(retained.carrier.pair(), second_pair);
    assert_ne!(retained.carrier.pair(), first_pair);
}
