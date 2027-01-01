#[test]
fn diagnostic_cannot_yield_before_ordinary_raw_receipt() {
    let pending = OrdinaryReadback {
        frame: 185,
        raw_received: false,
    };
    assert_eq!(movement_writer_frame(true, Some(pending)), None);
    assert_eq!(movement_writer_frame(true, None), None);
    assert!(!movement_write_allows_control(
        movement_writer_frame(true, Some(pending)),
        false,
    ));
    assert_eq!(
        successor_preemption(Some((186, "ordinary_request_priority")), 186),
        Some("ordinary_request_priority")
    );
    assert_eq!(successor_preemption(Some((185, "pending_readback")), 186), None);
    assert_eq!(successor_preemption(Some((186, "control_not_selected")), 186), None);
    assert_eq!(successor_preemption(None, 186), None);
}
