#[test]
fn early_refusal_removes_credential_files() {
    use crate::shared::networking::connection::{ServerCredentials, private_process};

    let root = std::env::temp_dir().join(format!("wreckshop-refusal-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let bind = "127.0.0.1:47103".parse().unwrap();
    let mut issuer = ServerCredentials::provision(&root, "early-refusal", bind, false).unwrap();
    let directory = root.join(".data/tmp/connect-early-refusal");
    issuer.issue(1, &directory.join("client-0.token")).unwrap();
    private_process::operation(&directory.join("tickets.list"), "write", &1u64.to_le_bytes())
        .unwrap();

    let reported = super::run_with_app(
        crate::runtime::launch::ServerConfig {
            experience: "absent".into(),
            bind,
            session_dir: directory.clone(),
        },
        || Ok(bevy::app::App::new()),
    );
    let left: Vec<_> = ["server.bin", "client-0.token", "tickets.list"]
        .into_iter()
        .filter(|name| directory.join(name).exists())
        .collect();
    std::fs::remove_dir_all(&root).unwrap();

    let error = reported.unwrap_err();
    assert_ne!(error, "could not load the provisioned live session");
    assert!(!error.contains("cleanup also failed"), "{error}");
    assert_eq!(left, Vec::<&str>::new());
}
