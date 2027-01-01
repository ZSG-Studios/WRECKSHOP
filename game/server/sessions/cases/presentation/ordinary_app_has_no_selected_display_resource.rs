#[test]
fn ordinary_app_has_no_selected_display_resource() {
    let app = crate::server::ordinary_app();
    assert!(observed(app.world()).is_none());
    assert!(!app.world().contains_resource::<ViewerPresentation>());
}
