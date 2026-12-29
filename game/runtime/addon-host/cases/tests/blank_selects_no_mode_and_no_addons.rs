#[test]
fn blank_selects_no_mode_and_no_addons() {
    let packages = Packages::new("blank");
    packages.assert_valid();
    fs::remove_dir_all(packages.path("addons")).unwrap();
    packages.assert_valid();
}
