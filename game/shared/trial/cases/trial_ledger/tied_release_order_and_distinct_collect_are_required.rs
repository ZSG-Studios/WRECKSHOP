#[test]
fn tied_release_order_and_distinct_collect_are_required() {
    let mut ledger = TrialLedger::<1>::new(Leg::Impaired, T).unwrap();
    let mut order = 0;
    let one = carrier(EventId::E1, 2);
    let three = carrier(EventId::E3, 4);
    source(
        &mut ledger,
        &mut order,
        EventId::E1,
        &one,
        Disposition::Retain,
    );
    source(
        &mut ledger,
        &mut order,
        EventId::E3,
        &three,
        Disposition::Retain,
    );
    let tied_second = Coordinate {
        origin: origin(EventId::E3),
        ordinal: 1,
        copy: CopyKind::Original,
        planned_tick: T + 5,
    };
    assert_eq!(
        ledger
            .observe(
                stamp(&mut order, T + 5),
                &three,
                Fact::Occurrence {
                    coordinate: tied_second,
                    phase: Phase::Released,
                }
            )
            .err(),
        Some(Gap::Phase)
    );
    let first = Coordinate {
        origin: origin(EventId::E1),
        ordinal: 0,
        copy: CopyKind::Original,
        planned_tick: T + 5,
    };
    for phase in [
        Phase::Released,
        Phase::Queued {
            last_collected: T + 4,
        },
    ] {
        ledger
            .observe(
                stamp(&mut order, T + 5),
                &one,
                Fact::Occurrence {
                    coordinate: first,
                    phase,
                },
            )
            .unwrap();
    }
    assert_eq!(
        ledger
            .observe(
                stamp(&mut order, T + 5),
                &one,
                Fact::Occurrence {
                    coordinate: first,
                    phase: Phase::Disposed(Outcome::Selected),
                }
            )
            .err(),
        Some(Gap::Phase)
    );
}
