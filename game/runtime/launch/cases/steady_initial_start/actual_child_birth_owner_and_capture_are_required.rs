#[test]
fn actual_child_birth_owner_and_capture_are_required() {
    assert!(bind_delivery(delivery(),7,8,9,[31,31,33],[31,31,33]).is_ok());
    for (pid,birth,owner,live,capture) in [
        (10,8,9,[31,31,33],[31,31,33]),(7,10,9,[31,31,33],[31,31,33]),
        (7,8,10,[31,31,33],[31,31,33]),(7,8,9,[32,31,33],[31,31,33]),
        (7,8,9,[31,31,34],[31,31,34]),(7,8,9,[31,31,33],[31,32,33])] {
        assert!(bind_delivery(delivery(),pid,birth,owner,live,capture).is_err());
    }
}
