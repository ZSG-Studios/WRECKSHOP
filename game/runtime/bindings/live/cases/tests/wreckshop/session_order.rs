#[test]
fn session_order() {
    assert!(Session::new(HELLO).host(&SEND).is_err());
    reject_incorrect_handshake();
    reject_invalid_load_sequence();
    let mut session = ready();
    session.host(&SEND).unwrap();
    session.worker(&RECEIVE).unwrap();
    session.host(&Frame::Unload { instance: 2 }).unwrap();
    session.host(&Frame::Shutdown).unwrap();
    assert!(session.host(&Frame::Hello(HELLO)).is_err());
}
