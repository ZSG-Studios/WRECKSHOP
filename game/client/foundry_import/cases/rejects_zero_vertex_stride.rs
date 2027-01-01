#[test]
fn rejects_zero_vertex_stride() {
    assert!(morph_target_count(0, 0, false, 6).is_err());
}
