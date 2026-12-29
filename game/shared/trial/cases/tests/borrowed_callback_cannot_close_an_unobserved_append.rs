#[test]
fn borrowed_callback_cannot_close_an_unobserved_append() {
    let mut recent = Recent::default();
    let mut source = TrialSource::<3>::new();
    let mut calls = Vec::new();
    for event in 0..2 {
        let input = right(event);
        let root = source.form_result(event, input, 996 + u64::from(event));
        let request = TrialRequest::Authored(FormedTrialIntent::from_result(input, root));
        recent.submit(
            request,
            &mut source,
            |_| panic!("unexpected setup action"),
            |kind, value| {
                assert_eq!(value.provenance().unwrap().kind, kind);
                let owned = value.owned_for_append();
                calls.push((
                    *owned.intent(),
                    owned.pair().unwrap(),
                    owned.provenance().unwrap(),
                ));
                if calls.len() == 2 {
                    None
                } else {
                    Some(AppendResult::Appended)
                }
            },
        );
    }
    assert_eq!(calls.len(), 3);
    let labels = calls
        .iter()
        .map(|c| (c.2.event, c.2.kind))
        .collect::<Vec<_>>();
    assert_eq!(
        labels,
        [
            (0, AppendKind::Original),
            (0, AppendKind::Retry),
            (1, AppendKind::Original)
        ]
    );
    assert_eq!(
        [calls[0].0, calls[1].0, calls[2].0],
        [right(0), right(0), right(1)]
    );
    assert_eq!(calls[0].1.formation, calls[1].1.formation);
    assert_ne!(calls[0].1.occurrence, calls[1].1.occurrence);
    assert_ne!(calls[1].1.formation, calls[2].1.formation);
    let mut rows = source.ledger().attempts();
    assert_eq!(
        rows.next().unwrap().completion,
        Some((1, AppendResult::Appended))
    );
    let retry = rows.next().unwrap();
    assert_eq!(retry.kind, AppendKind::Retry);
    assert_eq!(retry.completion, None);
    assert_eq!(
        rows.next().unwrap().completion,
        Some((2, AppendResult::Appended))
    );
    assert!(rows.next().is_none());
}
