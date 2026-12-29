#[test]
fn missing_source_keeps_the_ordinary_value() {
    let (mut fixture, item) = released();
    let before = CallbackValue::Released(&item).ordinary();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Released(&item),
        T,
        Some(stamp(6, T)),
        None,
    );
    assert!(matches!(
        record.provenance,
        TrialCallbackProvenance::Unavailable
    ));
    assert!(record.observed.source.is_none());
    let after = CallbackValue::Released(&item).ordinary();
    assert_eq!(before.input, after.input);
    assert_eq!(before.peer, after.peer);
    assert_eq!(before.reliable, after.reliable);
}
