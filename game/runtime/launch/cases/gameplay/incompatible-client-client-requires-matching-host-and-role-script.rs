#[test]
fn client_requires_matching_host_and_role_script() {
    let plan = proposal(Mode::Impaired);
    check_role_scripts(plan);
    assert!(check_client(ClientRole::A, true, plan, proposal(Mode::Zero)).is_err());
}
