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
}
