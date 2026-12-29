#[test]
fn w22_reparent_event_names_child_and_parent() {
    let (mut world, _, b) = parent_and_child();
    let c = world
        .create(prop(3, None, Transform::from_xyz(1.0, 0.0, 0.0)))
        .unwrap();
    world.reparent(c, b).unwrap();
    world.update();
    assert_eq!(
        world.events(),
        [
            WorldEvent::Created {
                id: id(1),
                parent: None
            },
            WorldEvent::Created {
                id: id(2),
                parent: Some(id(1))
            },
            WorldEvent::Created {
                id: id(3),
                parent: None
            },
            WorldEvent::Reparented {
                id: id(3),
                parent: id(2)
            },
        ]
    );
    // Line 1 names the world, so the fourth event is line 5.
    assert_eq!(world.report()[4], "event reparented 3 parent 2");
}
