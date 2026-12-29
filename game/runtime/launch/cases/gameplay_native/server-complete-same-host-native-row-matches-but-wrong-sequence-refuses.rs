#[test]
fn complete_same_host_native_row_matches_but_wrong_sequence_refuses() {
    let (header, row, mut source) = matched_native_row();
    source.source_sequence = NonZeroU64::new(6).unwrap();
    assert!(verify(header, row, source).is_err());
}
