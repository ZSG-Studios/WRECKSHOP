#[test]
fn missing_refused_and_mismatched_acceptance_never_dispatch() {
    let (scope, proposal, refused, mismatched) = refused_and_mismatched_receipts();
    assert!(accepted(None, scope, proposal).is_err());
    assert_eq!(
        accepted(Some(refused), scope, proposal),
        Err(Refusal::HostRefused)
    );
    assert!(accepted(Some(mismatched), scope, proposal).is_err());
}
