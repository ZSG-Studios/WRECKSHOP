#[test]
fn live_project_requires_both_realms_and_exact_rust_dependency() {
    use crate::runtime::selection::resolve_in;
    let packages = live_packages("live-profiles");
    let error = || resolve_in(&packages.0, &packages.path("exports"), "movement").unwrap_err();
    for realm in ["client", "server"] {
        let profile = format!("experiences/movement/{realm}/profile.toml");
        let original = fs::read(packages.path(&profile)).unwrap();
        packages.replace(&profile, "[\"movement-rust\"]", "[]");
        assert!(error().contains("both realm profiles"));
        packages.write(&profile, original);
    }
    let manifest = "addons/rust/movement/addon.toml";
    packages.replace(manifest, "0.1.0", "0.2.0");
    assert!(error().contains("movement-rust@0.1.0"));
    packages.replace(manifest, "0.2.0", "0.1.0");
    packages.replace(manifest, "movement-rust", "other-rust");
    assert!(error().contains("missing addon movement-rust"));
}
