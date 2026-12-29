#[test]
fn original_connected_identity_is_observed_once() {
    let mut s = OriginalOccurrence::default();
    assert_eq!(s.observe((9, 42), true), Decision::First);
    assert_eq!(s.observe((9, 42), false), Decision::None);
}
