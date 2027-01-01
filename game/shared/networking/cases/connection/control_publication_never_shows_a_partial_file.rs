// Draft. Target: game/shared/networking/cases/connection/; include! in connection.rs `mod tests`.
// A control file appears only complete: the write stages `<name>.pending` and renames it.
#[cfg(windows)]
#[test]
fn control_publication_never_shows_a_partial_file() {
    let (root, directory, _credentials) = provisioned("control-publication");
    let request = directory.join("control-1.request");
    let pending = directory.join("control-1.request.pending");

    // A staged file that cannot be created must leave the final name absent.
    std::fs::write(&pending, b"left over").unwrap();
    let blocked = files::write_new(&request, b"whole request");
    let published_while_blocked = request.exists();
    let kept = std::fs::read(&pending);

    std::fs::remove_file(&pending).unwrap();
    let written = files::write_new(&request, b"whole request");
    let published = files::read(&request);
    let staged_left = pending.exists();
    std::fs::remove_dir_all(&root).unwrap();

    assert!(blocked.is_err());
    assert!(!published_while_blocked);
    assert_eq!(kept.unwrap(), b"left over");
    written.unwrap();
    assert_eq!(published.unwrap(), b"whole request");
    assert!(!staged_left);
}
