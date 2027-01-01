#[test]
fn an_expired_ticket_is_refused_and_a_live_one_is_answered() {
    // A free loopback port, and a session key made by this case.
    let endpoint = free_endpoint();
    let root = std::env::temp_dir().join(format!("wreckshop-expiry-{}", std::process::id()));
    std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
    let mut credentials = ServerCredentials::provision(&root, "expiry", endpoint, false).unwrap();
    let directory = root.join(".data/tmp/connect-expiry");
    let (expired, live) = (directory.join("expired.token"), directory.join("live.token"));
    credentials.issue_for(1, &expired, 0).unwrap();
    credentials.issue(1, &live).unwrap();
    // A second past an ordinary lifetime is refused and writes nothing.
    let over = directory.join("over.token");
    let overlong = credentials.issue_for(1, &over, TOKEN_SECONDS.unsigned_abs() + 1);
    let overlong = (overlong.is_err(), over.exists());

    let offered = answers(endpoint, credentials.private_key(), &[&expired, &live]);
    credentials.cleanup().unwrap();
    std::fs::remove_dir_all(&root).unwrap();

    assert_eq!(overlong, (true, false));
    // Kind 2 is netcode's challenge, the answer to an accepted request.
    assert_eq!(
        offered,
        [
            (vec!["invalid packet: connect token expired".to_string()], None),
            (Vec::new(), Some(2)),
        ]
    );
}
