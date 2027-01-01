#[test]
fn connecting_close_disconnects_before_successful_exit() {
    assert_disconnect_before_success(None, "pending_connection");
}
