#[test]
fn stalled_tick_recorder_preserves_committed_lane_and_solves() {
    use crate::shared::diagnostics::tests::{check_pressure_capture, start_stalled_writer};

    let baseline = run_pressure_lane(None, || {});
    // Timeout is a deadlock guard for the writer. Channels prove parking and release.
    let (recorder, resume, read) = start_stalled_writer(Duration::from_secs(60));
    assert_eq!(run_pressure_lane(Some(recorder), resume), baseline);
    let output = read();
    check_pressure_capture(&output, true).unwrap();
    assert_pressure_capture_refusals(&output);
}
