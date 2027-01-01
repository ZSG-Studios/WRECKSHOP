#[test]
fn operator_stop_proceeds_after_a_session_fault() {
    use SessionState::{Closed, Idle, Open};
    assert_eq!(ready(Closed, 3), Some(true));
    assert_eq!(ready(Open, 0), Some(false));
    assert_eq!(ready(Open, 1), None);
    assert_eq!(ready(Idle, 0), None);
}
