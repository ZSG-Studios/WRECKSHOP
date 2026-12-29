#[test]
fn package_request_is_a_ceiling_on_policy_restoration() {
    let mut a = Authority::from_policy(SessionPolicy(7), RequestedGrants::new(5).unwrap());
    assert_eq!(a.policy.mask(), 5);
    a.set_policy(SessionPolicy(0)).unwrap();
    assert_eq!(a.policy.mask(), 0);
    a.set_policy(SessionPolicy(7)).unwrap();
    assert_eq!(a.policy.mask(), 0);
    a.collect(1).unwrap();
    assert_eq!(a.policy.mask(), 5);
    assert!(RequestedGrants::new(8).is_err());
}
