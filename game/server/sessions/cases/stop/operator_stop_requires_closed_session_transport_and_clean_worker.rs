#[test]
fn operator_stop_requires_closed_session_transport_and_clean_worker() {
    use SessionState::{Closed, Open};
    assert_eq!(complete(Some(true), Some(true), true, Closed), Ok(true));
    assert_eq!(complete(Some(true), Some(true), true, Open), Ok(false));
    assert_eq!(complete(Some(true), Some(true), false, Closed), Ok(false));
    assert_eq!(complete(None, Some(true), true, Closed), Ok(false));
    assert!(complete(Some(false), Some(true), true, Closed).is_err());
    assert_eq!(complete(Some(true), None, true, Closed), Ok(false));
    assert!(complete(Some(true), Some(false), true, Closed).is_err());
}
