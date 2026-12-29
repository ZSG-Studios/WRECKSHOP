#[test]
fn missing_and_unsuccessful_callbacks_are_distinct() {
    let mut source = TrialSource::<2>::new();
    let input = right(0);
    let root = source.form_result(0, input, 996).unwrap();
    let first = source.begin(input, Some(root), AppendKind::Original);
    let second = source.begin(input, Some(root), AppendKind::Retry);
    source.finish(&second, AppendKind::Retry, AppendResult::NotAppended);
    source.finish(&second, AppendKind::Retry, AppendResult::Appended);
    let mut rows = source.ledger().attempts();
    let missing = rows.next().unwrap();
    assert_eq!(missing.occurrence, first.pair().unwrap().occurrence);
    assert_eq!(missing.completion, None);
    assert_eq!(
        rows.next().unwrap().completion,
        Some((1, AppendResult::NotAppended))
    );
    assert_eq!(source.losses().unmatched_completions, 1);
    assert!(!source.locally_accounted());
}
