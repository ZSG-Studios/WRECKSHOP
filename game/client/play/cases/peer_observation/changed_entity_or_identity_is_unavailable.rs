#[test]
fn changed_entity_or_identity_is_unavailable() {
    for pair in [(10, 42), (9, 43)] {
        let mut s = OriginalOccurrence::default();
        s.observe((9, 42), true);
        assert_eq!(s.observe(pair, false), Decision::Ambiguous);
    }
}
