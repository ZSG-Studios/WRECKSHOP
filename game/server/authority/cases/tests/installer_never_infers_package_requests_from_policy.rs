#[test]
fn installer_never_infers_package_requests_from_policy() {
    let mut app = App::new();
    app.insert_resource(
        SessionPolicy::parse("movement = true\nread_x = true\ncontact = true").unwrap(),
    );
    assert!(install(&mut app).is_err());
    assert!(!app.world().contains_resource::<Authority>());
    assert!(
        !app.world()
            .contains_resource::<crate::server::live::ReviewedAuthorityEdges>()
    );
}
