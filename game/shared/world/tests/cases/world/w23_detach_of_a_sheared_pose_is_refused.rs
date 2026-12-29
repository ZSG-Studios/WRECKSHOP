#[test]
fn w23_detach_of_a_sheared_pose_is_refused() {
    // Stretching X by 1.05 turns B's X axis from 45 to atan(1 / 1.05) = 43.6 degrees
    // and its Y axis from 135 to 136.4, which no rotation and scale can give.
    // At 1.0001 each axis turns by 5e-5 radians, five times the tolerance.
    for stretch in [1.05, 1.0001] {
        let (parent, child) = stretched_parent_and_child(stretch, FRAC_PI_4);
        assert_detach_refused(parent, child);
    }
}
