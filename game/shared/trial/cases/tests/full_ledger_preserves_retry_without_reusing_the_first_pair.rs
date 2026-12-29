#[test]
fn full_ledger_preserves_retry_without_reusing_the_first_pair() {
    let mut source = TrialSource::<1>::new();
    let input = right(0);
    let root = source.form_result(0, input, 996).unwrap();
    let first = source.begin(input, Some(root), AppendKind::Original);
    source.finish(&first, AppendKind::Original, AppendResult::Appended);
    let retry = source.begin(input, Some(root), AppendKind::Retry);
    assert_eq!(retry.intent(), &input);
    assert_eq!(retry.pair(), None);
    assert_eq!(
        source.ledger().first_error(),
        Some(ObservationError::Capacity)
    );
    assert_eq!(source.ledger().attempts().count(), 1);
    assert_eq!(source.losses().unavailable_pairs, 1);
}
