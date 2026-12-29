#[test]
fn equal_actions_do_not_alias_distinct_consumed_bytes() {
    let a = Script::parse_observed_source("1 2 take\n").unwrap();
    let b = Script::parse_observed_source("1 2 take # retained comment\n").unwrap();
    assert_eq!(a.0.len(), b.0.len());
    assert_eq!(a.0[0].target_tick, b.0[0].target_tick);
    assert_ne!(a.parsed_source_digest(), b.parsed_source_digest());
}
