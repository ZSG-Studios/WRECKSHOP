#[test]
fn partial_credential_write_removes_only_its_own_file() {
    let (root, directory, _credentials) = provisioned("partial-write");
    let path = directory.join("client-0.token");
    // The write creates the file with `left` in it, then fails.
    let cut_short = |left: &'static [u8]| {
        write_credential_with(&path, b"whole credential", |path, _| {
            files::write_new(path, left)?;
            Err(io::Error::other("cut short"))
        })
    };

    let partial = cut_short(b"whole");
    let removed = !path.exists();
    let unexpected = cut_short(b"other");
    let kept = std::fs::read(&path);
    std::fs::remove_dir_all(&root).unwrap();

    assert_eq!(partial.unwrap_err().to_string(), "cut short");
    assert!(removed);
    assert_eq!(unexpected.unwrap_err().to_string(), "cut short");
    assert_eq!(kept.unwrap(), b"other");
}
