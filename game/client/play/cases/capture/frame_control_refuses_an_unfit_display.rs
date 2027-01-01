#[test]
fn frame_control_refuses_an_unfit_display() {
    assert_eq!(
        frame_control_display_refusal(None),
        Some("display_refresh_unknown")
    );
    for millihertz in [60_000, 120_000] {
        assert_eq!(
            frame_control_display_refusal(Some(millihertz)),
            Some("display_refresh_not_above_120_hz"),
            "{millihertz}"
        );
    }
    assert_eq!(frame_control_display_refusal(Some(144_000)), None);
}
