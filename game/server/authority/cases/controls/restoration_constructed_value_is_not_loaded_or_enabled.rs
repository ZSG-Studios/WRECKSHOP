#[test]
fn restoration_constructed_value_is_not_loaded_or_enabled() {
    let mut slot = Restoration::new().unwrap();
    let owner = binding();
    slot.start(owner, || Ok(FakeValue::new())).unwrap();
    let value = constructed(&mut slot, owner);
    assert!(slot.adopted());
    assert!(!ready_for_activation(true, false, 11, 11));
    assert!(!ready_for_activation(true, true, 10, 11));
    closed(&mut slot, &value);
    assert_eq!(value.stops.load(Ordering::SeqCst), 1);
}
