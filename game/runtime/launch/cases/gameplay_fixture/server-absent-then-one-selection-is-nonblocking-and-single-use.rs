#[test]
fn absent_then_one_selection_is_nonblocking_and_single_use() {
    let (scope, native, record) = fixture();
    let host = HostCallbacks::new(scope);
    let mut next = host.next_selection();
    assert!(next().unwrap().is_none());
    host.supply(record, native).unwrap();
    assert!(host.supply(record, native).is_err());
    assert_eq!(next().unwrap().unwrap().proposal, record.proposal);
    assert!(next().is_err());
}
