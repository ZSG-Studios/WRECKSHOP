#[test]
fn restoration_failure_and_stop_wait_for_actual_disposal_exit() {
    let mut truth = TerminalTruth::default();
    assert_eq!(truth.observe(None), None);
    assert_eq!(truth.observe(Some(false)), Some(false));
    assert_eq!(truth.observe(Some(true)), Some(false));
    assert_eq!(truth.observe(None), Some(false));
    let current = FakeValue::new();
    let owner = binding();
    let mut failed: Restoration<FakeValue> = Restoration::new().unwrap();
    failed
        .start(owner, || {
            Err(io::Error::other("inert construction failure"))
        })
        .unwrap();
    assert_eq!(
        until(|| match failed.poll(owner, 10) {
            Err(reason) => Some(reason),
            Ok(None) => None,
            Ok(Some(_)) => panic!("unexpected inert value"),
        }),
        Refusal::Failed
    );
    closed(&mut failed, &current);
    let mut slot = Restoration::new().unwrap();
    let value = FakeValue::new();
    value.allow.store(false, Ordering::SeqCst);
    let _unblock = Unblock(value.allow.clone());
    let release = gated(&mut slot, binding(), value.clone());
    slot.stop(&current);
    release.send(()).unwrap();
    until(|| (value.stops.load(Ordering::SeqCst) == 1).then_some(()));
    assert_eq!(slot.cleanup(&current), None);
    assert!(slot.start(binding(), || Ok(FakeValue::new())).is_err());
    assert!(matches!(slot.poll(binding(), 10), Err(Refusal::Stopped)));
    value.allow.store(true, Ordering::SeqCst);
    assert!(until(|| slot.cleanup(&current)));
}
