#[test]
fn shared_deadline_intent_identities() {
    let selected=intent();
    assert_ne!(selected.run,selected.session);
    assert_eq!((selected.host_pid,selected.host_birth),(0,0));
    assert!(selected.validate_intent().is_ok());
    for value in [0_u64,u64::MAX] {
        assert!(DeadlineSelection {run:value,..intent()}.validate_intent().is_err());
        assert!(DeadlineSelection {session:value,..intent()}.validate_intent().is_err());
    }
}
