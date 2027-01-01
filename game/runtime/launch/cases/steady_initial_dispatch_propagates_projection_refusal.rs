#[test]
fn steady_initial_dispatch_propagates_projection_refusal() {
    let original = selected_start_fixture(steady_initial_start::Role::A);
    let result = selected_initial_window(&original, || Err("Current primary work area changed".into()));
    assert!(matches!(result, Err(reason) if reason == "Current primary work area changed"));
}
