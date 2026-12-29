#[test]
fn absent_sink_is_noop() {
    BootTrace::record(None, BootPhase::Handoff, None, None, None);
    let mut attempt = adapter_timing::Attempt::default();
    assert!(!attempt.first_observation());
    assert_eq!(attempt.disposal(), None);
}
