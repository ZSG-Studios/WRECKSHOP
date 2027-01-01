#[test]
fn hold_reports_an_added_input() {
    let folder = Folder::new("added");
    let tree = folder.0.join("tree");
    fs::create_dir_all(tree.join("nested")).unwrap();
    let later = folder.0.join("later");
    let mut held = Held::default();
    held.add("tree", &tree).unwrap();
    held.add("absent", &later).unwrap();
    assert!(held.unchanged());
    assert!(fs::rename(&tree, folder.0.join("moved")).is_err());

    fs::write(&later, "appeared").unwrap();
    assert!(!held.unchanged());
    fs::remove_file(&later).unwrap();
    assert!(held.unchanged());

    // A change is visible to the next check, without a wait, and stays visible.
    let added = tree.join("nested/added");
    fs::write(&added, "new").unwrap();
    assert!(!held.unchanged());
    fs::remove_file(&added).unwrap();
    assert!(!held.unchanged());
}
