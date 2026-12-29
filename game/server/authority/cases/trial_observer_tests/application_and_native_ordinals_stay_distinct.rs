#[test]
fn application_and_native_ordinals_stay_distinct() {
    let (mut fixture, item) = released();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Released(&item),
        T,
        Some(stamp(6, T)),
        Some(raw()),
    );
    assert_eq!(record.current.unwrap().get(), 6);
    assert_eq!(record.observed.source.unwrap().collect_ordinal, 900);
    assert!(matches!(record.prior, TrialPriorCallback::NoneObserved));
    // CallbackRecord has no callbackRef field or native sequence allocator.
    assert!(matches!(
        record.into_fact(),
        AuthorityFact::GameplayTrialCollected(_)
    ));
}
