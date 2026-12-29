#[test]
fn repeated_projection_preserves_each_real_occurrence() {
    let mut source = TrialLedger::new();
    let root = source.form_result(0, right(), 996).unwrap();
    for (kind, ordinal) in [(AppendKind::Original, 1), (AppendKind::Retry, 2)] {
        let value = source.begin(right(), Some(root), kind);
        for _ in 0..2 {
            let GameplayInput::Motion(route, copy) = motion(kind, value.owned_for_append())
            else {
                panic!("lost motion")
            };
            assert_eq!(route, kind);
            let label = copy.provenance().unwrap();
            assert_eq!(copy.intent(), &right());
            assert_eq!(label.event, 0);
            assert_eq!(label.kind, kind);
            assert_eq!(label.pair.formation, root);
            assert_eq!(label.pair.occurrence.get(), ordinal);
        }
    }
    assert_eq!(source.ledger().attempts().count(), 2);
    assert!(source.ledger().attempts().all(|a| a.completion.is_none()));
}
