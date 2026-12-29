#[test]
fn w20_detach_without_a_parent_is_refused() {
    let (mut world, a, _) = parent_and_child();
    world.update();
    let before = world.report();
    assert_eq!(world.detach(a), Err(WorldError::NotAttached(id(1))));
    assert_unchanged(&before, &mut world);
}
