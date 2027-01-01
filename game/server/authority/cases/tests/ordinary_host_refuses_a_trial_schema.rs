#[test]
fn ordinary_host_refuses_a_trial_schema() {
    let mut app = App::new();
    app.insert_resource(SessionPolicy(7))
        .insert_resource(RequestedGrants(7))
        .insert_resource(crate::shared::networking::ProjectVersion {
            schema: 3,
            digest: [1; 32],
        });
    assert_eq!(install(&mut app), Err("invalid resolved project identity".into()));
}
