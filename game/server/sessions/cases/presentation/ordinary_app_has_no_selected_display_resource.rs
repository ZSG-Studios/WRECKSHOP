#[test]
fn ordinary_app_has_no_selected_display_resource() {
    let app = App::new();
    assert!(observed(app.world()).is_none());
    assert!(!app.world().contains_resource::<ViewerPresentation>());
}
