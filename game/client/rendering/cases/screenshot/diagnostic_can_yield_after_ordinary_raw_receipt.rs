#[test]
fn diagnostic_can_yield_after_ordinary_raw_receipt() {
    let ready = OrdinaryReadback {
        frame: 185,
        raw_received: true,
    };
    assert_eq!(movement_writer_frame(true, Some(ready)), Some(185));
    assert_eq!(movement_writer_frame(false, Some(ready)), None);
    let writer_frame = movement_writer_frame(true, Some(ready));
    assert!(movement_write_allows_control(writer_frame, false));
    assert!(!movement_write_allows_control(writer_frame, true));
}
