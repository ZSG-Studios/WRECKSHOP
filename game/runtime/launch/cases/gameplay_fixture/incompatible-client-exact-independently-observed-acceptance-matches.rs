#[test]
fn exact_independently_observed_acceptance_matches() {
    let (scope, proposal, receipt) = matching_receipt();
    assert_eq!(accepted(Some(receipt), scope, proposal), Ok(proposal));
}
