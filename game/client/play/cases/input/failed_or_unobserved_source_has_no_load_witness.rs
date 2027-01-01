#[test]
fn failed_or_unobserved_source_has_no_load_witness() {
    assert!(Script::parse_observed_source("not a script").is_err());
    assert!(Script::parse_observed_source("").is_err());
    for source in ["not a script", ""] {
        let result = Script::parse_movement_source(source, true, |_| {
            panic!("invalid script emitted a witness")
        });
        assert!(result.is_err());
    }
    Script::parse_movement_source("1 2 take\n", false, |_| {
        panic!("unsupervised script emitted a witness")
    })
    .unwrap();
    assert_eq!(
        Script::parse_source("1 2 take\n")
            .unwrap()
            .parsed_source_digest(),
        None
    );
}
