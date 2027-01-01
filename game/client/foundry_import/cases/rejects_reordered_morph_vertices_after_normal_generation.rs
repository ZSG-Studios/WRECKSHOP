#[test]
fn rejects_reordered_morph_vertices_after_normal_generation() {
    assert_eq!(
        import("reordered.glb", false).unwrap_err(),
        "Primitive 0/0: Morph vertex indexing changed during import"
    );
}
