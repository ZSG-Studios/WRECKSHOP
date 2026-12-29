#[test]
fn grants_missing_denied_unknown_refused_addition_waits_for_collect() {
    assert_eq!(SessionPolicy::parse("").unwrap().mask(), 0);
    assert!(SessionPolicy::parse("movemnt=true").is_err());
    let mut a = Authority::new(SessionPolicy(0));
    a.set_policy(SessionPolicy(7)).unwrap();
    assert_eq!(a.policy.mask(), 0);
    a.collect(1).unwrap();
    assert_eq!(a.policy.mask(), 7);
}
