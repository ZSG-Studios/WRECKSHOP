#[test]
fn refused_issuer_setup_removes_credential_files() {
    let root = std::env::temp_dir().join(format!("wreckshop-issuer-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let credentials = ServerCredentials::provision(
        &root,
        "issuer-refusal",
        "127.0.0.1:47101".parse().unwrap(),
        false,
    )
    .unwrap();
    let session = root.join(".data/tmp/connect-issuer-refusal");
    std::fs::write(session.join("issuer.toml"), "version = 9\n").unwrap();
    let started = LocalIssuer::start(&session, credentials, None, Default::default());
    let key_left = session.join("server.bin").exists();
    std::fs::remove_dir_all(&root).unwrap();
    assert!(started.is_err());
    assert!(!key_left, "private key file survived a failed startup");
}
