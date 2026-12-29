#[test]
fn failed_formation_preserves_the_unpaired_action() {
    let mut source = TrialSource::<1>::new();
    let input = right(1);
    let result = source.form_result(1, input, 997);
    assert_eq!(result, Err(ObservationError::UnexpectedFormation));
    let entry = FormedTrialIntent::from_result(input, result);
    let value = source.begin_formed(&entry, AppendKind::Original);
    assert_eq!(value.owned_for_append().intent(), &input);
    assert_eq!(value.owned_for_append().pair(), None);
    source.finish(&value, AppendKind::Original, AppendResult::Appended);
    assert_eq!(source.losses().formation_failures, 1);
    assert_eq!(source.losses().unavailable_pairs, 1);
    assert_eq!(source.ledger().attempts().count(), 0);
    assert!(!source.locally_accounted());
}
