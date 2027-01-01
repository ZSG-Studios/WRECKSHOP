#[test]
fn failed_startup_step_removes_credential_files() {
    let root = std::env::temp_dir().join(format!("wreckshop-startup-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let mut credentials = crate::shared::networking::connection::ServerCredentials::provision(
        &root,
        "startup-refusal",
        "127.0.0.1:47102".parse().unwrap(),
        false,
    )
    .unwrap();
    let key = root.join(".data/tmp/connect-startup-refusal/server.bin");
    assert!(key.exists());
    let step: Result<(), String> = Err("control install refused".into());
    let reported = super::or_cleanup(step, &mut credentials);
    let key_left = key.exists();
    std::fs::remove_dir_all(&root).unwrap();
    assert_eq!(reported, Err("control install refused".into()));
    assert!(!key_left);
}
