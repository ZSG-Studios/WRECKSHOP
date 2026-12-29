#[test]
fn w18_detach_from_a_zero_scale_parent_is_refused() {
    let mut flat = Transform::from_xyz(2.0, 0.0, 0.0);
    flat.scale = [0.0; 3].into();
    assert_detach_refused(flat, Transform::from_xyz(0.0, 3.0, 0.0));
}
