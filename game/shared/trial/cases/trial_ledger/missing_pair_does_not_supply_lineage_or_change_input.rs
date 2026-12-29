#[test]
fn missing_pair_does_not_supply_lineage_or_change_input() {
    let mut ledger = TrialLedger::<1>::new(Leg::Zero, T).unwrap();
    let event = EventId::E0;
    let value = TrialCarrier::EvidenceUnavailable(intent(event));
    let gap = ledger
        .observe(
            Stamp {
                order: number(1),
                tick: T,
            },
            &value,
            Fact::Raw(Arrival {
                event,
                raw: origin(event).raw,
                kind: ArrivalKind::Original,
            }),
        )
        .err();
    assert_eq!(gap, Some(Gap::MissingPair));
    assert!(*value.intent() == intent(event));
    assert!(ledger.plan_at(T).is_some());
    assert_eq!(ledger.finish(T + 57), Err(Gap::MissingPair));
}
