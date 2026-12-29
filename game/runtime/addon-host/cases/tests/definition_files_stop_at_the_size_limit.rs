#[test]
fn definition_files_stop_at_the_size_limit() {
    let packages = Packages::new("size");
    for path in [
        "experiences/blank/experience.toml",
        "addons/rust/movement/client/profile.toml",
    ] {
        let text = fs::read_to_string(packages.path(path)).unwrap();
        let padded = |size: usize| format!("{text}{}", "#".repeat(size - text.len()));
        packages.write(path, padded(65_536));
        packages.assert_valid();
        packages.write(path, padded(65_537));
        packages.assert_refused("blank", &format!("{path} exceeds size limit"));
        packages.write(path, text);
    }
    assert_eq!(FILE_LIMIT, 65_536);
}
