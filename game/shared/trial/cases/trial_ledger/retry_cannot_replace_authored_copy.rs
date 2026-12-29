#[test]
fn retry_cannot_replace_authored_copy() {
    let mut ledger = TrialLedger::<1>::new(Leg::Impaired, T).unwrap();
    let mut order = 0;
    let value = carrier(EventId::E1, 2);
    source(
        &mut ledger,
        &mut order,
        EventId::E1,
        &value,
        Disposition::Retain,
    );
    let retry = carrier_with_kind(EventId::E1, 9, AppendKind::Retry);
    ledger
        .observe(
            stamp(&mut order, T + 5),
            &retry,
            Fact::Raw(Arrival {
                event: EventId::E1,
                raw: RawRef(number(7)),
                kind: ArrivalKind::Retry,
            }),
        )
        .unwrap();
    let coordinate = Coordinate {
        origin: origin(EventId::E1),
        ordinal: 2,
        copy: CopyKind::Copy,
        planned_tick: T + 6,
    };
    assert_eq!(
        ledger
            .observe(
                stamp(&mut order, T + 6),
                &retry,
                Fact::Occurrence {
                    coordinate,
                    phase: Phase::Released,
                }
            )
            .err(),
        Some(Gap::UnexpectedKey)
    );
}
