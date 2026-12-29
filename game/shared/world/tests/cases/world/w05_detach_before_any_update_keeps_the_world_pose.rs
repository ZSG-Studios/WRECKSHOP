#[test]
fn w05_detach_before_any_update_keeps_the_world_pose() {
    let (mut world, _, b) = parent_and_child();
    world.detach(b).unwrap();
    world.update();
    assert_eq!(world.parent(b).unwrap(), None);
    assert_eq!(world.local(b).unwrap(), Transform::from_xyz(2.0, 3.0, 0.0));
    assert_eq!(position(world.pose(b).unwrap()), [2.0, 3.0, 0.0]);
}
