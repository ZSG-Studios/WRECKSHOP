#[test]
fn exact_original_roles_accept_without_starting_a_client() {
    for role in [Role::A, Role::B] {
        let (request, original, placement) = fixture(role);
        assert!(verify(request, &original, &placement).is_ok());
    }
}
