#[test]
fn packs_a_small_module_to_the_expected_bytes() {
    assert_eq!(pack(&linked(), 1, FRAMEWORK).unwrap(), expected());
}
