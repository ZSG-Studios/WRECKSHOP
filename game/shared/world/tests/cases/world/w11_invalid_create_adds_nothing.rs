#[test]
fn w11_invalid_create_adds_nothing() {
    let (mut world, a, _, _) = after_reuse();
    let before = world.report();
    let origin = Transform::from_xyz(0.0, 0.0, 0.0);
    assert_eq!(
        world.create(prop(2, None, origin)),
        Err(WorldError::DuplicateId(id(2)))
    );
    assert_eq!(
        world.create(prop(4, None, Transform::from_xyz(f32::NAN, 0.0, 0.0))),
        Err(WorldError::InvalidTransform(id(4)))
    );
    assert_eq!(
        world.create(prop(4, Some(a), origin)),
        Err(WorldError::Stale(HandleField::Generation))
    );
    assert_unchanged(&before, &mut world);
    assert_eq!(world.resolve(id(4)), Err(WorldError::UnknownId(id(4))));
}
