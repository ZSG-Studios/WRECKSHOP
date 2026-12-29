#[test]
fn two_frozen_release_lists_preserve_the_owned_context() {
    let impaired = [(5, E1), (5, E3), (6, E1), (7, E0), (8, E0), (13, E4)];
    let zero = [(0, E0), (1, E1), (2, E2), (3, E3), (4, E4)];
    for (leg, expected) in [(Leg::Zero, &zero[..]), (Leg::Impaired, &impaired[..])] {
        let mut trial = Fixture::<_, 1>::new(leg, T).unwrap();
        let mut actual = Vec::new();
        let mut copies = 0;
        for offset in 0..=FINAL_OFFSET {
            let tick = T + offset;
            if let Some(&event) = [E0, E1, E2, E3, E4].get(offset as usize) {
                match trial.at_source(tick, event, source(event, true), |_, _, _, _| {}) {
                    SourceResult::Dropped(value) => {
                        assert_eq!(leg, Leg::Impaired);
                        assert_eq!(value, (E2, 160));
                    }
                    SourceResult::Retained => assert!(leg == Leg::Zero || event != E2),
                    SourceResult::Immediate(_) => panic!("expected finite source"),
                }
            }
            trial.release_due(
                tick,
                |value| {
                    copies += 1;
                    *value
                },
                |_, item| {
                    assert_eq!(item.value, (item.event, 160));
                    assert_eq!(item.source_tick, T + u64::from(item.event.source_offset()));
                    assert_eq!(item.available_tick + 1, item.source_tick);
                    assert_eq!(item.actual_release_tick, item.planned_tick);
                    assert_eq!(usize::from(item.ordinal), actual.len());
                    let is_copy = leg == Leg::Impaired && matches!(offset, 6 | 8);
                    assert_eq!(item.copy == CopyKind::Copy, is_copy);
                    assert_eq!(item.coordinate.unwrap().origin.event, item.event);
                    actual.push((item.actual_release_tick - T, item.event));
                },
            );
        }
        assert_eq!(actual.as_slice(), expected);
        assert_eq!(copies, if leg == Leg::Impaired { 2 } else { 0 });
        // The fixture alone cannot declare the independent ledger complete.
        assert!(
            trial
                .finish(T + FINAL_OFFSET, |_, _, _| panic!("held value"))
                .is_err()
        );
    }
}
