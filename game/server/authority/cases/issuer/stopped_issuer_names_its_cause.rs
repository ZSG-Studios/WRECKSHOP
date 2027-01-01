#[test]
fn stopped_issuer_names_its_cause() {
    let root = std::env::temp_dir().join(format!("wreckshop-issuer-stop-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let credentials = ServerCredentials::provision(
        &root,
        "issuer-stop",
        "127.0.0.1:47102".parse().unwrap(),
        false,
    )
    .unwrap();
    let session = root.join(".data/tmp/connect-issuer-stop");
    operation(&session.join("issuer.toml"), "write", b"version = 1\n").unwrap();
    operation(&session.join("issue-1.request"), "write", b"player = 9\nordinal = 1\n").unwrap();
    let issuer = LocalIssuer::start(&session, credentials, None, Default::default()).unwrap();
    let until = Instant::now() + Duration::from_secs(30);
    while !matches!(&issuer.state, Some(State::Running { join, .. }) if join.is_finished()) {
        assert!(Instant::now() < until, "the refused request did not stop the issuer");
        thread::sleep(Duration::from_millis(5));
    }
    let finished = issuer.finish();
    std::fs::remove_dir_all(&root).unwrap();
    assert_eq!(
        finished,
        Err("local issuer stopped: ticket request refused; diagnostics preserved".into())
    );
}
