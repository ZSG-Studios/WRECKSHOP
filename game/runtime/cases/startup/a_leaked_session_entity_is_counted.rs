#[test]
fn a_leaked_session_entity_is_counted() {
    let mut app = blank_app();
    app.add_systems(OnEnter(SessionState::Open), |mut commands: Commands| {
        commands.spawn(Session);
    });
    let (exit, lines) = finish_session(app);
    assert_eq!(exit, AppExit::error());
    assert_eq!(lines.last().map(String::as_str), Some("remaining 1"));
}
