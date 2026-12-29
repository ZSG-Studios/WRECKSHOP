#[test]
fn exact_released_value_projects_the_actual_collect() {
    let (mut fixture, item) = released();
    let value = CallbackValue::Released(&item);
    let ordinary = value.ordinary();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        value,
        T,
        Some(stamp(6, T)),
        Some(raw()),
    );
    assert_eq!(ordinary.input, intent());
    assert!(!ordinary.reliable);
    assert_eq!(record.observed.source, Some(raw()));
    let TrialCallbackProvenance::Release(release) = record.provenance else {
        panic!("missing genuine release")
    };
    assert_eq!(release.source.input.player, 7);
    assert_eq!(release.source.original_arrival_ordinal, 1);
    assert_eq!(release.actual_release_tick, T);
    assert!(matches!(
        record.into_fact(),
        AuthorityFact::GameplayTrialCollected(_)
    ));
}
