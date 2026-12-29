#[test]
fn contact_denial_rejects_original_capture_mismatch() {
    assert!(decode(&wire("A", 13, 20, 9), 10, 11, 99).is_err());
    assert!(decode(&wire("A", 13, 20, 9), 99, 11, 13).is_err());
}
