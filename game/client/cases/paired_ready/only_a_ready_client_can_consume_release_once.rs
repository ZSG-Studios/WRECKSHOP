#[test]
fn only_a_ready_client_can_consume_release_once() {
    use Phase::*;

    assert_eq!(WaitingForFrame.next(false, false), Ok(WaitingForFrame));
    assert!(WaitingForFrame.next(false, true).is_err());
    assert!(WaitingForFrame.next(true, true).is_err());
    assert_eq!(WaitingForFrame.next(true, false), Ok(WaitingForRelease));
    assert_eq!(WaitingForRelease.next(true, false), Ok(WaitingForRelease));
    assert_eq!(WaitingForRelease.next(false, false), Ok(WaitingForRelease));
    assert_eq!(
        WaitingForRelease.next(false, true),
        Err("paired client lost its drawable primary window before release")
    );
    assert_eq!(WaitingForRelease.next(true, true), Ok(Finished));
    assert_eq!(Finished.next(true, true), Ok(Finished));
}
