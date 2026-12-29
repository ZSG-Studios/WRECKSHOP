#[test]
fn w07_destroying_a_parent_is_refused() {
    let (mut world, a, b) = parent_and_child();
    world.update();
    let before = world.report();
    assert_eq!(world.destroy(a), Err(WorldError::HasChildren(id(1))));
    assert_unchanged(&before, &mut world);
    assert_eq!(world.resolve(id(1)), Ok(a));
    assert_eq!(world.resolve(id(2)), Ok(b));
}
