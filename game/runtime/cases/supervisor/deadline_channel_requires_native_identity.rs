#[test]
fn deadline_channel_requires_native_identity() {
    assert!(intent().validate_intent().is_ok());
    let _positive=DeadlineTrace::channel(DeadlineSelection {host_pid:42,host_birth:54,..intent()}).expect("valid native channel before identity refusals");
    for (host_pid,host_birth) in [(0,0),(42,0),(0,54)] {
        assert!(DeadlineTrace::channel(DeadlineSelection {host_pid,host_birth,..intent()}).is_err());
    }
}
