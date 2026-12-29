#[test]
fn restoration_timely_ready_retains_exact_owner_and_single_value() {
    let mut slot = Restoration::new().unwrap();
    let owner = binding();
    let value = FakeValue::new();
    let witness = value.clone();
    slot.start(owner, move || Ok(value)).unwrap();
    let value = constructed(&mut slot, owner);
    assert!(Arc::ptr_eq(&value.stops, &witness.stops));
    assert!(ready_for_activation(slot.adopted(), true, 11, 11));
    slot.activated();
    assert!(!slot.active() && !slot.adopted());
    assert!(matches!(slot.poll(owner, 11), Err(Refusal::Changed)));
    // The regular caller now owns the activated value and its ordinary shutdown.
    value.request_stop();
    closed(&mut slot, &value);
    assert_eq!(value.stops.load(Ordering::SeqCst), 1);
}
