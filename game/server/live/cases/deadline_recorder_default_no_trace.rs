// INERT fixture: tests the real no-trace recorder branch only, not full Host startup.
#[test]
fn deadline_recorder_default_no_trace() {
    assert!(std::env::var_os("WRECKSHOP_LIVE_TRACE").is_none(),"fixture precondition: no inherited trace; do not mutate environment");
    let mut app=App::new();
    install_recorder(&mut app).unwrap();
    assert!(!app.world().contains_resource::<Recorder>());
    assert!(!app.world().contains_resource::<observations::Sink>());
    assert!(!app.world().contains_resource::<AcceptedDeadlineRecorder>());
    assert!(!app.world().contains_resource::<observations::DeadlineCaptureSelection>());
    assert!(!app.world().contains_resource::<observations::DeadlineCaptureClaim>());
    assert!(!app.world().contains_resource::<NativeProtocolStageCapture>());
}