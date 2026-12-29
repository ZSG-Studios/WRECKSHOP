#[test]
fn w04_self_parent_changes_nothing() {
    let (mut world, a, _) = parent_and_child();
    world.update();
    let before = world.report();
    assert_eq!(
        world.reparent(a, a),
        Err(WorldError::Cycle {
            child: id(1),
            parent: id(1)
        })
    );
    assert_unchanged(&before, &mut world);
}
