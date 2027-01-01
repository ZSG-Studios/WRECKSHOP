#[test]
fn accepted_directions_are_single_steps_clamped_at_both_ends() {
    const EXPECTED_LIMIT_MM: i32 = 9_000;
    const EXPECTED_STEP_MM: i32 = 10;

    let assert_pose = |app: &App, expected_mm: i32| {
        let lane = app.world().resource::<Lane>();
        assert_eq!(lane.x_mm(), expected_mm);
        let body = app.world().get::<Transform>(lane.body).unwrap();
        assert!((body.translation.x - expected_mm as f32 / 1_000.0).abs() < 1e-6);
    };

    for sign in [-1, 1] {
        let start = sign * (EXPECTED_LIMIT_MM - EXPECTED_STEP_MM);
        let mut app = headless(start, true, true);
        let mut lane = app.world_mut().resource_mut::<Lane>();
        assert!(!lane.queue_step(2));
        assert!(lane.queue_step(sign));
        assert!(!lane.queue_step(-sign));
        advance(&mut app, 1);
        assert_pose(&app, sign * EXPECTED_LIMIT_MM);

        assert!(app.world_mut().resource_mut::<Lane>().queue_step(sign));
        advance(&mut app, 1);
        assert_pose(&app, sign * EXPECTED_LIMIT_MM);

        assert!(app.world_mut().resource_mut::<Lane>().queue_step(-sign));
        advance(&mut app, 1);
        assert_pose(&app, start);
    }
}
