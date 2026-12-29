#[test]
fn w01_child_pose_follows_its_parent() {
    let (mut world, _, b) = parent_and_child();
    world.update();
    assert_eq!(position(world.pose(b).unwrap()), [2.0, 3.0, 0.0]);
}
