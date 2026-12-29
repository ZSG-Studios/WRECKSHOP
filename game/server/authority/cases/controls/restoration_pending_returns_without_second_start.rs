#[test]
fn restoration_pending_returns_without_second_start() {
    let mut slot = Restoration::new().unwrap();
    let owner = binding();
    let current = FakeValue::new();
    let value = FakeValue::new();
    let release = gated(&mut slot, owner, value.clone());
    assert!(matches!(slot.poll(owner, 10), Ok(None)));
    assert!(slot.start(owner, || Ok(FakeValue::new())).is_err());
    slot.stop(&current);
    release.send(()).unwrap();
    assert!(until(|| slot.cleanup(&current)));
    assert_eq!(value.stops.load(Ordering::SeqCst), 1);
    assert_eq!(current.stops.load(Ordering::SeqCst), 0);
}
