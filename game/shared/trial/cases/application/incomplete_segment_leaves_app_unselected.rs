#[test]
fn incomplete_segment_leaves_app_unselected() {
    let mut app = App::new();
    for tick in [4, u64::MAX - 56] {
        assert_eq!(
            register_trial(&mut app, Leg::Zero, tick),
            Err("gameplay trial segment cannot cover the fixture")
        );
        assert!(!app.world().contains_resource::<TrialApplication>());
    }
    register_trial(&mut app, Leg::Zero, u64::MAX - 57).unwrap();
}
