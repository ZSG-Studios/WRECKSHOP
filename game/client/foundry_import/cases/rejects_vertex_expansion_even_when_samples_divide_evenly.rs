#[test]
fn rejects_vertex_expansion_even_when_samples_divide_evenly() {
    assert_eq!(
        morph_target_count(4, 6, true, 12),
        Err("Morph vertex layout changed from 4 to 6".into())
    );
}
