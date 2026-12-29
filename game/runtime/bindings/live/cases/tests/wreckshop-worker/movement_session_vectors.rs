#[test]
fn movement_session_vectors() {
    let (to_worker, to_host) = movement_pipes();
    let (sent, returned) = exchange_movement_frames(&to_worker, &to_host);
    assert_eq!(sent, to_worker);
    assert_eq!(returned, to_host);
}
