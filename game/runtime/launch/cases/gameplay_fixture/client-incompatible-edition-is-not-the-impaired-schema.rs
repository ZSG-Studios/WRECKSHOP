#[test]
fn incompatible_edition_is_not_the_impaired_schema() {
    let (scope, native, record) = fixture();
    let mut bad = record;
    bad.scope.project_schema = 4;
    bad.proposal.mode = Mode::Impaired;
    assert!(admit(bad, bad.scope, native).is_err());
    assert_eq!(scope.project_schema, 3);
}
