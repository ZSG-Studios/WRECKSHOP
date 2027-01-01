#[test]
fn rejects_partial_sample_stride() {
    assert!(morph_target_count(3, 3, false, 5).is_err());
}
