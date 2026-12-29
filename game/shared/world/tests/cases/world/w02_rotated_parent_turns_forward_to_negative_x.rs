#[test]
fn w02_rotated_parent_turns_forward_to_negative_x() {
    let (mut world, child) = rotated_parent_and_child();
    world.update();
    assert_close(position(world.pose(child).unwrap()), [1.0, 0.0, 0.0]);
}
