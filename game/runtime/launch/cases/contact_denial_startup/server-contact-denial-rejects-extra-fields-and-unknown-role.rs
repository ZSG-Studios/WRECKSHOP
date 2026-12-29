#[test]
fn contact_denial_rejects_extra_fields_and_unknown_role() {
    assert!(decode(&(wire("A", 13, 20, 9) + "|extra"), 10, 11, 13).is_err());
    assert!(decode(&wire("BClean", 13, 20, 9), 10, 11, 13).is_err());
}
