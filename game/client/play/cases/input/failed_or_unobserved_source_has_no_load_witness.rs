#[test]
fn failed_or_unobserved_source_has_no_load_witness() {
    assert!(Script::parse_observed_source("not a script").is_err());
    assert!(Script::parse_observed_source("").is_err());
    assert_eq!(
        Script::parse_source("1 2 take\n")
            .unwrap()
            .parsed_source_digest(),
        None
    );
}
