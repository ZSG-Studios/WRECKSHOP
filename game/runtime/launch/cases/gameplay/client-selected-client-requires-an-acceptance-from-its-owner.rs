#[test]
fn selected_client_requires_an_acceptance_from_its_owner() {
    check_missing_host_acceptance();
    let accepted = proposal(Mode::Impaired);
    assert_eq!(require_host_acceptance(|| Ok(Some(accepted))), Ok(accepted));
}
