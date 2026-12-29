#[test]
fn lane_and_rapier_use_the_expected_sixty_hertz_period() {
    let app = headless(-100, true, true);
    let world = app.world();
    assert_eq!(world.resource::<Time<Fixed>>().timestep(), EXPECTED_PERIOD);
    assert!(matches!(
        world.resource::<physics2d::TimestepMode>(),
        physics2d::TimestepMode::Fixed { dt, substeps: 1 } if *dt == EXPECTED_PERIOD.as_secs_f32()
    ));
    assert!(matches!(
        world.resource::<physics3d::TimestepMode>(),
        physics3d::TimestepMode::Fixed { dt, substeps: 1 } if *dt == EXPECTED_PERIOD.as_secs_f32()
    ));
}
