#[test]
fn late_source_cannot_be_relabelled() {
    let mut ledger = TrialLedger::<1>::new(Leg::Zero, T).unwrap();
    let event = EventId::E0;
    let value = carrier(event, 1);
    assert_eq!(
        ledger
            .observe(
                Stamp {
                    order: number(1),
                    tick: T + 1
                },
                &value,
                Fact::Raw(Arrival {
                    event,
                    raw: origin(event).raw,
                    kind: ArrivalKind::Original,
                })
            )
            .err(),
        Some(Gap::Source),
    );
    assert_eq!(
        ledger
            .observe(
                Stamp {
                    order: number(2),
                    tick: T
                },
                &value,
                Fact::Source(origin(event))
            )
            .err(),
        Some(Gap::ClockOrOrder),
    );
}
