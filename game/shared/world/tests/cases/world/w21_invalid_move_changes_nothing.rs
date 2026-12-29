#[test]
fn w21_invalid_move_changes_nothing() {
    let (mut world, _, b) = parent_and_child();
    world.update();
    let before = world.report();
    for bad in [f32::NAN, f32::INFINITY, f32::NEG_INFINITY] {
        assert_eq!(
            world.move_to(b, [0.0, bad, 0.0]),
            Err(WorldError::InvalidTransform(id(2)))
        );
    }
    assert_unchanged(&before, &mut world);
    assert_eq!(world.local(b), Ok(Transform::from_xyz(0.0, 3.0, 0.0)));
}
