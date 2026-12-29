#[test]
fn same_entity_reconnection_is_not_an_original_occurrence() {
    let mut s = OriginalOccurrence::default();
    s.observe((9, 42), true);
    assert_eq!(s.observe((9, 42), true), Decision::Ambiguous);
}
