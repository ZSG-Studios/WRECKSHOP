#[test]
fn equal_actions_do_not_alias_distinct_consumed_bytes() {
    let original = "1 2 take\n";
    let with_comment = "1 2 take # retained comment\n";
    let a = Script::parse_observed_source(original).unwrap();
    let b = Script::parse_observed_source(with_comment).unwrap();
    assert_eq!(a.0.len(), b.0.len());
    assert_eq!(a.0[0].target_tick, b.0[0].target_tick);
    assert_ne!(a.parsed_source_digest(), b.parsed_source_digest());

    let observe = |source: &str| {
        let mut witness = None;
        let script = Script::parse_movement_source(source, true, |line| {
            witness = Some(line.to_owned());
        })
        .unwrap();
        assert_eq!(script.0.len(), 1);
        assert_eq!(script.0[0].target_tick, 2);
        assert_eq!(script.0[0].action, Action::Take);
        witness.unwrap()
    };
    assert_ne!(observe(original), observe(with_comment));
}
