#[test]
fn contact_denial_client_scope_is_full_width_correlation_only() {
    let d = decode(&wire("A", 13, 20, u64::MAX), 10, 11, 13).unwrap();
    assert_eq!(d.scope_token, u64::MAX);
    assert!(decode(&wire("B", 14, 20, 9), 10, 11, 14).is_ok());
}
