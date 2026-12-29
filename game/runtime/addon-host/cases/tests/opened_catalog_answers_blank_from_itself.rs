#[test]
fn opened_catalog_answers_blank_from_itself() {
    const MANIFEST: &str = "experiences/blank/experience.toml";
    let packages = Packages::new("opened");
    // A version of its own shows which package answered.
    packages.replace(MANIFEST, "0.1.0", "0.9.0");
    let describe = || Catalog::open(&packages.0).unwrap().describe(Some("blank"));
    assert_eq!(
        describe().unwrap(),
        "experience blank 0.9.0 | mode none | client and server: none"
    );
    fs::remove_dir_all(packages.path("experiences/blank")).unwrap();
    assert_eq!(describe().unwrap_err(), "unknown experience blank");
}
