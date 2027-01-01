#[test]
fn connected_close_disconnects_bound_epoch_before_successful_exit() {
    assert_disconnect_before_success(Some(73), "local");
}
