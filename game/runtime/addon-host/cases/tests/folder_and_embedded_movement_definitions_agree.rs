#[test]
fn folder_and_embedded_movement_definitions_agree() {
    let embedded = Catalog::builtin().unwrap();
    let folder = Catalog::open(repository()).unwrap();
    for id in embedded.experiences.keys().chain(embedded.addons.keys()) {
        assert_eq!(embedded.describe(Some(id)), folder.describe(Some(id)));
    }
}
