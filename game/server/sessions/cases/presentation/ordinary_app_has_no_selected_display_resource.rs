{
    let app = App::new();
    assert!(observed(app.world()).is_none());
    assert!(!app.world().contains_resource::<ViewerPresentation>());
}
