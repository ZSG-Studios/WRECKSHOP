#[test]
fn accepted_directions_are_single_steps_clamped_at_both_ends() {
    for sign in [-1, 1] {
        let start = sign * (LIMIT_MM - STEP_MM);
        let mut app = headless(start, true, true);
        let mut lane = app.world_mut().resource_mut::<Lane>();
        assert!(!lane.queue_step(2));
        assert!(lane.queue_step(sign));
        assert!(!lane.queue_step(-sign));
        advance(&mut app, 1);
        assert_eq!(app.world().resource::<Lane>().x_mm(), sign * LIMIT_MM);

        assert!(app.world_mut().resource_mut::<Lane>().queue_step(sign));
        advance(&mut app, 1);
        assert_eq!(app.world().resource::<Lane>().x_mm(), sign * LIMIT_MM);

        assert!(app.world_mut().resource_mut::<Lane>().queue_step(-sign));
        advance(&mut app, 1);
        let lane = app.world().resource::<Lane>();
        assert_eq!(lane.x_mm(), start);
        let body = app.world().get::<Transform>(lane.body).unwrap();
        assert!((body.translation.x - metres(start)).abs() < 1e-6);
    }
}
