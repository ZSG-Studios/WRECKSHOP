#[test]
fn registered_rapier_buffers_release_all_ten_thousand_crossings() {
    let (app, initial, peak) = crossings(CROSSINGS, true, true);
    assert!(peak > initial);
    assert_eq!(
        app.world()
            .resource::<Messages<physics3d::CollisionEvent>>()
            .len(),
        initial
    );
}
