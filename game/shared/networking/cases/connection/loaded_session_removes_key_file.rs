#[test]
fn loaded_session_removes_key_file() {
    // The issuer writes two tickets and the list; the caller then loads them.
    let session = |name: &str, endpoint: SocketAddr| {
        let root = std::env::temp_dir().join(format!("wreckshop-{name}-{}", std::process::id()));
        std::fs::create_dir_all(root.join(".data/tmp")).unwrap();
        let mut issuer = ServerCredentials::provision(&root, name, endpoint, false).unwrap();
        let directory = root.join(".data/tmp").join(format!("connect-{name}"));
        for index in 0..2u64 {
            let ticket = directory.join(format!("client-{index}.token"));
            issuer.issue(index + 1, &ticket).unwrap();
        }
        files::write_new(&directory.join("tickets.list"), &2u64.to_le_bytes()).unwrap();
        (root, directory, issuer)
    };

    let (root, directory, issuer) = session("load-key", free_endpoint());
    let mut loaded = ServerCredentials::load_session(&directory).unwrap();
    let held = remaining(&directory);
    let same_key = loaded.private_key() == issuer.private_key();
    // A ticket written before the load, offered to a host that holds only the loaded key.
    let offered = answers(
        loaded.endpoint(),
        loaded.private_key(),
        &[&directory.join("client-0.token")],
    );
    let issued = loaded.issue(3, &directory.join("client-2.token")).is_ok();
    let cleaned = loaded.cleanup().is_ok();
    let left = remaining(&directory);
    std::fs::remove_dir_all(&root).unwrap();

    // A ticket that someone else removed still fails the cleanup, which removes nothing.
    let (root, directory, _issuer) = session("load-gone", free_endpoint());
    let mut loaded = ServerCredentials::load_session(&directory).unwrap();
    std::fs::remove_file(directory.join("client-0.token")).unwrap();
    let refused = loaded.cleanup().is_err();
    let kept = remaining(&directory);
    std::fs::remove_dir_all(&root).unwrap();

    // A server file changed between load and removal is refused and left alone.
    let (root, directory, _issuer) = session("load-swap", free_endpoint());
    let file = directory.join("server.bin");
    let mut unretired = ServerCredentials::load(&file).unwrap();
    std::fs::write(&file, "changed").unwrap();
    let swapped = unretired.retire_server_file().is_err();
    let after = std::fs::read(&file);
    std::fs::remove_dir_all(&root).unwrap();

    assert!(swapped);
    assert_eq!(after.unwrap(), b"changed");
    assert_eq!(held, ["client-0.token", "client-1.token", "tickets.list"]);
    assert!(same_key);
    // Kind 2 is netcode's challenge, the answer to an accepted request.
    assert_eq!(offered, [(Vec::new(), Some(2))]);
    assert!(issued);
    assert!(cleaned);
    assert!(left.is_empty());
    assert!(refused);
    assert_eq!(kept, ["client-1.token", "tickets.list"]);
}
