#[test]
fn zero_keeps_five_genuine_source_pairs() {
    let mut ledger = TrialLedger::<1>::new(Leg::Zero, T).unwrap();
    let mut order = 0;
    for (i, event) in EVENTS.into_iter().enumerate() {
        let value = carrier(event, i as u64 + 1);
        source(&mut ledger, &mut order, event, &value, Disposition::Retain);
        full_occurrence(
            &mut ledger,
            &mut order,
            Coordinate {
                origin: origin(event),
                ordinal: i as u8,
                copy: CopyKind::Original,
                planned_tick: T + i as u64,
            },
            &value,
            Outcome::Selected,
        );
    }
    assert_eq!(ledger.finish(T + 57), Ok(()));
}
