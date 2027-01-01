#[test]
fn hold_refuses_writes_while_held() {
    let folder = Folder::new("write");
    let parent = folder.0.join("parent");
    fs::create_dir(&parent).unwrap();
    let input = parent.join("input");
    fs::write(&input, "original").unwrap();
    let mut held = Held::default();
    held.add("file", &input).unwrap();

    // The path keeps naming the held file, so a hash by path reads it.
    assert!(fs::rename(&parent, folder.0.join("swapped")).is_err());
    assert!(OpenOptions::new().write(true).open(&input).is_err());
    assert!(fs::remove_file(&input).is_err());
    assert!(fs::rename(&input, folder.0.join("moved")).is_err());
    assert_eq!(fs::read_to_string(&input).unwrap(), "original");

    drop(held);
    fs::write(&input, "after release").unwrap();
}
