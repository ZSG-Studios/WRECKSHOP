#[test]
fn distinct_realms_cover_only_declared_and_available_addons() {
    fn movement(catalog: &mut Catalog) -> &mut ExperiencePackage {
        catalog.experiences.get_mut("movement").unwrap()
    }
    let mut catalog = Catalog::builtin().unwrap();
    movement(&mut catalog).server.addons = vec!["movement-c".into()];
    assert_eq!(
        catalog.select("movement").unwrap_err(),
        "experience movement: server selects undeclared addon movement-c"
    );

    movement(&mut catalog)
        .manifest
        .addons
        .push("movement-c".into());
    catalog.select("movement").unwrap();
    assert_eq!(
        catalog.describe(Some("movement")).unwrap(),
        "experience movement 0.1.0 | mode movement | client: movement-rust | server: movement-c"
    );

    movement(&mut catalog).client.addons.clear();
    assert_eq!(
        catalog.select("movement").unwrap_err(),
        "experience movement: addon movement-rust is in neither realm"
    );
    movement(&mut catalog)
        .client
        .addons
        .push("movement-rust".into());
    catalog.addons.remove("movement-c");
    assert_eq!(
        catalog.select("movement").unwrap_err(),
        "experience movement: missing addon movement-c"
    );
}
