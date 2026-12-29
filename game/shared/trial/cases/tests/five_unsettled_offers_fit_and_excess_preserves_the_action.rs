#[test]
fn five_unsettled_offers_fit_and_excess_preserves_the_action() {
    let mut source = TrialLedger::new();
    let mut recent = Recent::default();
    let mut calls = [0; 5];
    for event in 0..5 {
        let input = right(event);
        let root = source.form_result(event, input, 996 + u64::from(event));
        let request = TrialRequest::Authored(FormedTrialIntent::from_result(input, root));
        recent.submit(
            request,
            &mut source,
            |_| panic!("unexpected setup"),
            |kind, value| {
                assert_eq!(value.provenance().unwrap().kind, kind);
                let label = value.provenance().unwrap();
                let count = &mut calls[usize::from(label.event)];
                assert_eq!(value.intent(), &right(label.event));
                assert_eq!(
                    label.kind,
                    if *count == 0 {
                        AppendKind::Original
                    } else {
                        AppendKind::Retry
                    }
                );
                *count += 1;
                Some(AppendResult::Appended)
            },
        );
    }
    assert_eq!(calls, [5, 4, 3, 2, 1]);
    assert!(source.locally_accounted());
    let first = source.ledger().formations().next().unwrap().root;
    let excess = source.begin(right(0), Some(first), AppendKind::Retry);
    assert_eq!(excess.intent(), &right(0));
    assert!(excess.provenance().is_none());
    assert_eq!(source.ledger().attempts().count(), 15);
    assert_eq!(
        source.ledger().first_error(),
        Some(ObservationError::Capacity)
    );
    assert_eq!(source.losses().unavailable_pairs, 1);
    assert!(!source.locally_accounted());
}
