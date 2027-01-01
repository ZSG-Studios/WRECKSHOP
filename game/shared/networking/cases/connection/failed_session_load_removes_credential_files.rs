#[test]
fn failed_session_load_removes_credential_files() {
    // A damaged ticket is unverified, so only that file stays.
    let (root, directory, mut issuer) = provisioned("load-ticket");
    for index in 0..3u64 {
        let ticket = directory.join(format!("client-{index}.token"));
        issuer.issue(index + 1, &ticket).unwrap();
    }
    files::write_new(&directory.join("tickets.list"), &3u64.to_le_bytes()).unwrap();
    std::fs::write(directory.join("client-1.token"), "damaged").unwrap();
    let refused = ServerCredentials::load_session(&directory).is_err();
    let left = remaining(&directory);
    std::fs::remove_dir_all(&root).unwrap();
    assert!(refused);
    assert_eq!(left, ["client-1.token"]);

    // Without the list, the fixed ticket names are still removed.
    let (root, directory, mut issuer) = provisioned("load-list");
    for index in 0..2u64 {
        let ticket = directory.join(format!("client-{index}.token"));
        issuer.issue(index + 1, &ticket).unwrap();
    }
    std::fs::write(directory.join("notes.txt"), "unknown").unwrap();
    let refused = ServerCredentials::load_session(&directory).is_err();
    let left = remaining(&directory);
    std::fs::remove_dir_all(&root).unwrap();
    assert!(refused);
    assert_eq!(left, ["notes.txt"]);
}
