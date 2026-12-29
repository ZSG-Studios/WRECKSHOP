#[test]
fn retry_without_an_original_invocation_is_never_promoted() {
    let mut source = TrialSource::<1>::new();
    let root = source.form_result(0, right(0), 996).unwrap();
    let value = source.begin(right(0), Some(root), AppendKind::Retry);
    assert_eq!(value.provenance(), None);
    assert_eq!(value.intent(), &right(0));
    assert_eq!(
        source.ledger().first_error(),
        Some(ObservationError::UnexpectedKind)
    );
    assert_eq!(source.losses().unavailable_pairs, 1);
}
