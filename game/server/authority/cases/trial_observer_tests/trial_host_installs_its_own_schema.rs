#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[test]
fn trial_host_installs_its_own_schema() {
    use super::super::{install, ProtocolApproval, RequestedGrants, SessionPolicy};
    use bevy::prelude::App;

    let schema = crate::shared::trial::TRIAL_SCHEMA;
    let host = |version: u32| {
        let mut app = App::new();
        app.insert_resource(SessionPolicy(7))
            .insert_resource(RequestedGrants(7))
            .insert_resource(crate::shared::networking::ProjectVersion {
                schema: version,
                digest: [1; 32],
            });
        crate::shared::trial::register_trial_host(
            &mut app,
            crate::shared::trial::timeline::Leg::Zero,
        )
        .unwrap();
        install(&mut app)
    };
    assert_eq!(host(schema), Ok(()));
    assert!(host(1).is_err());
    assert!(ProtocolApproval::compare(71, schema, schema, [1; 32], [1; 32]).is_ok());
    assert!(ProtocolApproval::compare(71, 1, schema, [1; 32], [1; 32]).is_err());
}
