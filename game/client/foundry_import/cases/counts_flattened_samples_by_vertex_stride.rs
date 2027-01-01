#[test]
fn counts_flattened_samples_by_vertex_stride() {
    assert_eq!(morph_target_count(3, 3, false, 6), Ok(2));
}
