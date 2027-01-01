#[test]
fn rejects_removed_indices_even_when_vertex_count_is_unchanged() {
    assert_eq!(
        morph_target_count(3, 3, true, 6),
        Err("Morph vertex indexing changed during import".into())
    );
}
