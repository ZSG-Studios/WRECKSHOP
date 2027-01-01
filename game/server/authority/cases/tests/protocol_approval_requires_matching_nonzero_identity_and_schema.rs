#[test]
fn protocol_approval_requires_matching_nonzero_identity_and_schema() {
    let expected = [19; 32];
    assert_eq!(
        ProtocolApproval::compare(71, 1, 1, expected, expected)
            .unwrap()
            .attempt,
        71
    );
    assert!(ProtocolApproval::compare(0, 1, 1, expected, expected).is_err());
    assert!(ProtocolApproval::compare(71, 2, 1, expected, expected).is_err());
    assert!(ProtocolApproval::compare(71, 1, 1, [20; 32], expected).is_err());
    assert!(ProtocolApproval::compare(71, 1, 1, [0; 32], [0; 32]).is_err());
}
