#[test]
fn source_labels_survive_reversed_observation_and_owned_copies() {
    let mut source = TrialSource::<10>::new();
    for event in 0..5 {
        let intent = right(event);
        let root = source
            .form_result(event, intent, 996 + u64::from(event))
            .unwrap();
        let original = source.begin(intent, Some(root), AppendKind::Original);
        source.finish(&original, AppendKind::Original, AppendResult::Appended);
        let retry = source.begin(intent, Some(root), AppendKind::Retry);
        let first_seen = retry.owned_for_append();
        let last_seen = original.owned_for_append();
        for (value, expected) in [
            (&first_seen, AppendKind::Retry),
            (&last_seen, AppendKind::Original),
        ] {
            let facts = value.provenance().unwrap();
            assert_eq!(facts.event, event);
            assert_eq!(facts.kind, expected);
            assert_eq!(facts.pair.formation, root);
            assert_eq!(Some(facts.pair), value.pair());
            assert_eq!(value.intent(), &intent);
            assert_eq!(value.owned_for_append().provenance(), Some(facts));
        }
        assert_ne!(first_seen.pair(), last_seen.pair());
        source.finish(&retry, AppendKind::Retry, AppendResult::Appended);
    }
    assert!(source.locally_accounted());
}
