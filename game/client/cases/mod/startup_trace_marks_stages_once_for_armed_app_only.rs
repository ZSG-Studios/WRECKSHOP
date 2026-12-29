#[test]
fn startup_trace_marks_stages_once_for_armed_app_only() {
    let mut ordinary = App::new();
    mark_before_app_run(&mut ordinary);
    ordinary.update();
    assert!(!ordinary.world().contains_resource::<StartupTrace>());

    let mut traced = App::new();
    traced.add_plugins(bevy::time::TimePlugin);
    traced.add_systems(
        Update,
        (|mut trace: ResMut<StartupTrace>| trace.mark("fixture_presentation"))
            .in_set(play::ClientPresentation)
            .run_if(bevy::ecs::schedule::common_conditions::run_once),
    );
    install_startup_trace(&mut traced);
    mark_before_app_run(&mut traced);
    traced.update();
    traced.update();
    assert_eq!(
        traced.world().resource::<StartupTrace>().phases.as_slice(),
        [
            "before_run",
            "post_startup",
            "first",
            "before_fixed",
            "after_fixed",
            "fixture_presentation",
            "client_presentation_done",
            "post_update",
            "last",
        ],
    );
}
