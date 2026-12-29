#[test]
fn w03_cycle_changes_nothing() {
    let (mut world, a, b) = parent_and_child();
    world.update();
    let before = world.report();
    assert_eq!(
        world.reparent(a, b),
        Err(WorldError::Cycle {
            child: id(1),
            parent: id(2)
        })
    );
    assert_unchanged(&before, &mut world);

    // The refusal must not block a valid move: (2, 3, 0) plus local (1, 0, 0).
    let c = world
        .create(prop(3, None, Transform::from_xyz(1.0, 0.0, 0.0)))
        .unwrap();
    world.reparent(c, b).unwrap();
    world.update();
    assert_eq!(world.parent(c).unwrap(), Some(id(2)));
    assert_eq!(position(world.pose(c).unwrap()), [3.0, 3.0, 0.0]);
}
