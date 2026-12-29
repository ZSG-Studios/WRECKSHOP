#[test]
fn w19_detach_that_overflows_is_refused() {
    // Each position is finite. Their sum, 6e38, is above the f32 limit of 3.4e38.
    let far = Transform::from_xyz(3e38, 0.0, 0.0);
    assert_detach_refused(far, far);
}
