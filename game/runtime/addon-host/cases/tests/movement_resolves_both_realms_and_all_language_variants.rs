#[test]
fn movement_resolves_both_realms_and_all_language_variants() {
    let catalog = Catalog::builtin().unwrap();
    assert_eq!(catalog.experiences.len(), 1);
    assert_eq!(catalog.addons.len(), 9);
    assert_eq!(
        catalog.describe(Some("movement")).unwrap(),
        "experience movement 0.1.0 | mode movement | client and server: movement-rust"
    );
    for language in LANGUAGES {
        let id = format!("movement-{language}");
        assert_eq!(catalog.addons[&id].manifest.language, language);
        assert_eq!(
            catalog.describe(Some(&id)).unwrap(),
            format!("addon {id} 0.1.0 | client and server: addons/{language}/movement/shared/src")
        );
    }
    assert_eq!(
        catalog.describe(Some("movement-unknown")).unwrap_err(),
        "unknown builtin: movement-unknown"
    );
    for id in ["movement-javascript", "movement-typescript"] {
        assert_eq!(
            catalog.describe(Some(id)).unwrap_err(),
            format!("unknown builtin: {id}")
        );
    }
}
