#[test]
fn contact_denial_host_bound_to_allocated_capture() {
    assert!(decode(&wire("Host", 12, 0, 9), 10, 11, 12).is_ok());
    assert!(decode(&wire("Host", 13, 0, 9), 10, 11, 13).is_err());
}
