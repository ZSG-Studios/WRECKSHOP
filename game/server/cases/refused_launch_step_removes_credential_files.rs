#[test]
fn refused_launch_step_removes_credential_files() {
    use crate::shared::networking::connection::{ServerCredentials, private_process};

    let root = std::env::temp_dir().join(format!("wreckshop-launch-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let bind = "127.0.0.1:47103".parse().unwrap();
    let mut issuer = ServerCredentials::provision(&root, "launch-step", bind, false).unwrap();
    let directory = root.join(".data/tmp/connect-launch-step");
    issuer.issue(1, &directory.join("client-0.token")).unwrap();
    private_process::operation(&directory.join("tickets.list"), "write", &1u64.to_le_bytes())
        .unwrap();
    let config = crate::runtime::launch::ServerConfig {
        experience: "movement".into(),
        bind,
        session_dir: directory.clone(),
    };

    let reported = super::before_start::<()>(&config, Err("launch step refused".into()));
    let left: Vec<_> = ["server.bin", "client-0.token", "tickets.list"]
        .into_iter()
        .filter(|name| directory.join(name).exists())
        .collect();
    std::fs::remove_dir_all(&root).unwrap();

    assert_eq!(reported.unwrap_err(), "launch step refused");
    assert_eq!(left, Vec::<&str>::new());
}
