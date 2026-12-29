#[test]
fn restoration_late_result_is_disposed_without_adoption() {
    let mut slot = Restoration::new().unwrap();
    let owner = binding();
    let current = FakeValue::new();
    let value = FakeValue::new();
    let release = gated(&mut slot, owner, value.clone());
    assert!(matches!(slot.poll(owner, 20), Err(Refusal::Expired)));
    assert!(!slot.adopted());
    release.send(()).unwrap();
    closed(&mut slot, &current);
    assert_eq!(value.stops.load(Ordering::SeqCst), 1);
    assert_eq!(current.stops.load(Ordering::SeqCst), 0);
}
