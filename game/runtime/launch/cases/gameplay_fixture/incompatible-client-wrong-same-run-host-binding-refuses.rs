#[test]
fn wrong_same_run_host_binding_refuses() {
    let (mut scope, native, record) = fixture();
    scope.identity.host_process = NonZeroU64::new(9).unwrap();
    assert_eq!(admit(record, scope, native), Err(Refusal::InvalidSelection));
}
