#[test]
fn observed_cancelled_unreleased_is_preserved_without_synthetic_collect() {
    let mut ledger = TrialLedger::<1>::new(Leg::Impaired, T).unwrap();
    let mut order = 0;
    let event = EventId::E0;
    let value = carrier(event, 1);
    source(&mut ledger, &mut order, event, &value, Disposition::Retain);
    let fact = Fact::CancelledUnreleased(origin(event));
    let row = ledger
        .observe(stamp(&mut order, T + 1), &value, fact)
        .unwrap();
    assert_eq!(row.fact, fact);
    ledger.lifecycle_ended();
    assert_eq!(ledger.finish(T + 57), Err(Gap::LifecycleEnded));
}
