#[test]
fn explicit_legs_bind_selected_version_and_segment_once() {
    for leg in [Leg::Zero, Leg::Impaired] {
        let mut app = App::new();
        assert!(!app.world().contains_resource::<TrialApplication>());
        register_trial(&mut app, leg, 1000).unwrap();
        assert_eq!(
            register_trial(&mut app, Leg::Zero, 2000),
            Err("gameplay trial already registered")
        );
        let selected = app.world().resource::<TrialApplication>();
        #[cfg(feature = "test-incompatible-client")]
        assert_eq!(selected.schema(), 4);
        #[cfg(not(feature = "test-incompatible-client"))]
        assert_eq!(selected.schema(), 3);
        assert_eq!(selected.leg(), leg);
        assert_eq!(selected.segment_tick(), Some(1000));
    }
}
