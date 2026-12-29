#[test]
fn session_is_entered_and_left_once() {
    let (exit, lines) = finish_session(blank_app());
    assert_eq!(exit, AppExit::Success);
    assert_eq!(
        lines,
        [
            "loaded blank",
            "mode none",
            "client none",
            "server none",
            "session entered",
            "session left",
            "remaining 0",
        ]
    );
}
