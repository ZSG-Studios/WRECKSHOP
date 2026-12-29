#[test]
fn blank_is_described_from_its_folder_and_never_replaced() {
    let packages = Packages::new("describe");
    let mut catalog = Catalog::builtin().unwrap();
    assert_eq!(catalog.blank_from.as_deref(), Some(Path::new(".")));
    catalog.blank_from = Some(packages.0.clone());
    let describe = |id| catalog.describe(Some(id));
    assert_eq!(
        describe("blank").unwrap(),
        "experience blank 0.1.0 | mode none | client and server: none"
    );
    // The folder is read only for `blank`.
    assert_eq!(describe("absent").unwrap_err(), "unknown builtin: absent");

    fs::remove_dir_all(packages.path("experiences/blank")).unwrap();
    assert_eq!(describe("blank").unwrap_err(), "unknown experience blank");
    fs::remove_dir_all(packages.path("experiences")).unwrap();
    assert_eq!(describe("blank").unwrap_err(), "missing folder experiences");
}
