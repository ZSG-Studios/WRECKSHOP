#[test]
fn immediate_value_never_acquires_a_release() {
    let mut fixture = GameFixture::new(Leg::Zero, T).unwrap();
    let value = immediate();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Immediate(&value),
        T,
        Some(stamp(1, T)),
        Some(raw()),
    );
    assert_eq!(record.observed.source, Some(raw()));
    assert!(matches!(
        record.provenance,
        TrialCallbackProvenance::Unavailable
    ));
    assert_eq!(*value.carrier.intent(), intent());
}
