#[test]
fn contact_denial_rejects_replacement_attempt_and_zero_scope() {
    assert!(decode(&wire("A", 13, 20, 9).replace("|A|1|", "|A|2|"), 10, 11, 13).is_err());
    assert!(decode(&wire("A", 13, 20, 0), 10, 11, 13).is_err());
}
