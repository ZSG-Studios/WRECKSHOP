#[test]
fn wrong_clock_sample_does_not_claim_current_order() {
    let (mut fixture, item) = released();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Released(&item),
        T,
        Some(stamp(6, T + 1)),
        Some(raw()),
    );
    assert!(record.current.is_none());
    assert!(matches!(
        record.provenance,
        TrialCallbackProvenance::Unavailable
    ));
    assert_eq!(record.observed.collected_tick, T);
}
