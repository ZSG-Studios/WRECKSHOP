#[test]
fn unregistered_rapier_buffers_retain_all_ten_thousand_crossings() {
    let (app, _, peak) = crossings(CROSSINGS, true, false);
    let retained = app
        .world()
        .resource::<Messages<physics3d::CollisionEvent>>()
        .len();
    assert_eq!(peak, 2 * CROSSINGS as usize);
    assert_eq!(retained, peak);
}
