#[test]
fn one_session_exists_while_open_and_none_after() {
    let mut app = blank_app();
    app.finish();
    app.cleanup();
    let mut opened = false;
    for _ in 0..10 {
        app.update();
        let world = app.world_mut();
        let sessions = world
            .query_filtered::<(), With<Session>>()
            .iter(world)
            .count();
        let state = *world.resource::<State<SessionState>>().get();
        opened |= state == SessionState::Open;
        assert_eq!(
            sessions,
            usize::from(state == SessionState::Open),
            "{state:?}"
        );
        if app.should_exit().is_some() {
            assert!(opened);
            assert_eq!(state, SessionState::Closed);
            return;
        }
    }
    panic!("the session did not end");
}
