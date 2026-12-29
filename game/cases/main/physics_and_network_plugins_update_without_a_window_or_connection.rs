#[test]
fn physics_and_network_plugins_update_without_a_window_or_connection() {
    let mut app = App::new();
    app.add_plugins((MinimalPlugins, TransformPlugin, StatesPlugin, simulation));
    app.finish();
    app.cleanup();
    app.update();
    app.update();

    let world = app.world_mut();
    let mut contexts_2d = world.query::<&physics2d::DefaultRapierContext>();
    let mut contexts_3d = world.query::<&physics3d::DefaultRapierContext>();
    assert_eq!(contexts_2d.iter(world).count(), 1);
    assert_eq!(contexts_3d.iter(world).count(), 1);
}
