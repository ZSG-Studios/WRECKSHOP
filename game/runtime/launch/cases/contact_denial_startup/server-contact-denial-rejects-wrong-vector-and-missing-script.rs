#[test]
fn contact_denial_rejects_wrong_vector_and_missing_script() {
    assert!(
        decode(
            &wire("A", 13, 20, 9).replace(VECTOR, &"00".repeat(32)),
            10,
            11,
            13
        )
        .is_err()
    );
    assert!(
        decode(
            &wire("A", 13, 20, 9).replace(&"AB".repeat(32), &"00".repeat(32)),
            10,
            11,
            13
        )
        .is_err()
    );
}
