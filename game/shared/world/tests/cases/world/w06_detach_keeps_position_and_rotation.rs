#[test]
fn w06_detach_keeps_position_and_rotation() {
    let (mut world, child) = rotated_parent_and_child();
    world.detach(child).unwrap();
    world.update();
    let pose = world.pose(child).unwrap();
    assert_close(position(pose), [1.0, 0.0, 0.0]);
    // Half of 90 degrees about Y: sine and cosine of 45 degrees.
    assert_close(
        pose.rotation().to_array(),
        [0.0, 0.707_106_77, 0.0, 0.707_106_77],
    );
}
