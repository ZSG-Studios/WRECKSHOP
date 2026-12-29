#[test]
fn w09_old_handle_is_refused_by_every_operation() {
    let (mut world, a, b, c) = after_reuse();
    let before = world.report();
    let stale = WorldError::Stale(HandleField::Generation);
    assert_eq!(world.move_to(a, [9.0, 9.0, 9.0]), Err(stale));
    assert_eq!(world.reparent(a, b), Err(stale));
    assert_eq!(world.reparent(b, a), Err(stale));
    assert_eq!(world.detach(a), Err(stale));
    assert_eq!(world.destroy(a), Err(stale));
    assert_eq!(world.pose(a), Err(stale));
    assert_unchanged(&before, &mut world);
    assert_eq!(position(world.pose(c).unwrap()), [-4.0, 1.0, 0.0]);
}
