#[test]
fn mismatched_formation_never_labels_another_action() {
    let mut source = TrialSource::<2>::new();
    let root = source.form_result(0, right(0), 996).unwrap();
    let value = source.begin(right(1), Some(root), AppendKind::Original);
    assert_eq!(value.owned_for_append().provenance(), None);
    assert_eq!(value.intent(), &right(1));
    assert_eq!(source.losses().unavailable_pairs, 1);
    assert_eq!(source.ledger().attempts().count(), 0);
}
