#[test]
fn owned_copy_keeps_pair_and_retry_gets_a_new_occurrence() {
    let mut source = TrialSource::<6>::new();
    let input = right(0);
    let entry = FormedTrialIntent::from_result(input, source.form_result(0, input, 996));
    let initial = source.begin_formed(&entry, AppendKind::Original);
    let owned = initial.owned_for_append();
    assert_eq!(owned.intent(), &input);
    let first = initial.pair().unwrap();
    assert_eq!(owned.pair(), Some(first));
    source.finish(&initial, AppendKind::Original, AppendResult::Appended);
    let retry = source.begin_formed(&entry, AppendKind::Retry);
    let second = retry.pair().unwrap();
    assert_eq!(second.formation, first.formation);
    assert_ne!(second.occurrence, first.occurrence);
    assert_eq!(retry.intent(), &input);
    source.finish(&retry, AppendKind::Retry, AppendResult::Appended);

    for event in 1..5 {
        let input = right(event);
        let root = source
            .form_result(event, input, 996 + u64::from(event))
            .unwrap();
        let value = source.begin(input, Some(root), AppendKind::Original);
        source.finish(&value, AppendKind::Original, AppendResult::Appended);
    }
    assert_eq!(source.ledger().formations().count(), 5);
    assert_eq!(source.ledger().attempts().count(), 6);
    assert!(source.locally_accounted());
}
