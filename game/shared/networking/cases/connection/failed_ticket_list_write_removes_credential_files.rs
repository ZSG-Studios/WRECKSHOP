#[test]
fn failed_ticket_list_write_removes_credential_files() {
    let (root, directory, issuer) = provisioned("list-write");
    let list = directory.join("tickets.list");
    std::fs::write(&list, "earlier").unwrap();
    let refused = issuer.write_session(&directory, &[1, 2]).is_err();
    let left = remaining(&directory);
    let kept = std::fs::read(&list).unwrap();
    std::fs::remove_dir_all(&root).unwrap();
    assert!(refused);
    assert_eq!(left, ["tickets.list"]);
    assert_eq!(kept, b"earlier");
}
