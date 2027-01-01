// INERT direct include in supervisor.rs::tests; depends on timing_supervisor.
// Actual ordinary public entry points, nonfuture cutoff; no fake clock hook.
// This does not prove exact clock-read counts, file absence or runtime parity.
#[test]
fn unselected_expired_submit_keeps_capture_state_absent() {
    let (mut supervisor, requests, _) = timing_supervisor();
    let expired = Instant::now();
    assert!(!supervisor.deadline_capture_selected());
    assert_eq!(supervisor.try_exchange(HELD_ENVELOPE, HELD_RECORD, expired,
        ExchangeMode::Normal), Err(SubmitError::Expired));
    assert!(matches!(requests.try_recv(), Err(mpsc::TryRecvError::Empty)));
    assert!(supervisor.pending.is_none());
    assert!(supervisor.poll_reply().is_none());
    assert!(!supervisor.deadline_capture_selected());
    assert!(supervisor.deadline_points.iter().all(Option::is_none));
    assert_eq!(supervisor.deadline_overflow, 0);
}
