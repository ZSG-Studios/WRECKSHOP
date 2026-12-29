#[test]
fn impaired_exact_releases_keep_retry_separate_and_observed() {
    let mut ledger = TrialLedger::<1>::new(Leg::Impaired, T).unwrap();
    let mut order = 0;
    for (i, event) in EVENTS.into_iter().enumerate() {
        let decision = if i == 2 {
            Disposition::Drop
        } else {
            Disposition::Retain
        };
        source(
            &mut ledger,
            &mut order,
            event,
            &carrier(event, i as u64 + 1),
            decision,
        );
    }
    let retry = carrier_with_kind(EventId::E2, 9, AppendKind::Retry);
    let raw = RawRef(number(6));
    ledger
        .observe(
            stamp(&mut order, T + 5),
            &retry,
            Fact::Raw(Arrival {
                event: EventId::E2,
                raw,
                kind: ArrivalKind::Retry,
            }),
        )
        .unwrap();
    let retry_row = ledger
        .observe(
            stamp(&mut order, T + 5),
            &retry,
            Fact::RetryDisposed {
                retry: raw,
                origin: origin(EventId::E2),
                actual: Outcome::ExcludedRetry,
            },
        )
        .unwrap();
    assert_eq!(retry_row.pair, retry.pair().unwrap());
    // The public fixture checks actual per-occurrence chronology. A copy
    // can coalesce before its original's real target is settled.
    let occurrences = [
        (EventId::E1, CopyKind::Original, 5, 13, Outcome::Selected),
        (EventId::E3, CopyKind::Original, 5, 15, Outcome::Selected),
        (EventId::E1, CopyKind::Copy, 6, 6, Outcome::Coalesced),
        (EventId::E0, CopyKind::Original, 7, 12, Outcome::Selected),
        (EventId::E0, CopyKind::Copy, 8, 8, Outcome::Coalesced),
        (EventId::E4, CopyKind::Original, 13, 16, Outcome::Selected),
    ];
    for offset in 5..=16 {
        for (ordinal, (event, copy, release, settle, outcome)) in
            occurrences.into_iter().enumerate()
        {
            let value = carrier(event, 1 + u64::from(event.source_offset()));
            let coordinate = Coordinate {
                origin: origin(event),
                ordinal: ordinal as u8,
                copy,
                planned_tick: T + release,
            };
            if offset == release {
                for phase in [
                    Phase::Released,
                    Phase::Queued {
                        last_collected: T + offset - 1,
                    },
                    Phase::Collected,
                ] {
                    ledger
                        .observe(
                            stamp(&mut order, T + offset),
                            &value,
                            Fact::Occurrence { coordinate, phase },
                        )
                        .unwrap();
                }
            }
            if offset == settle {
                let phase = Phase::Disposed(outcome);
                let row = ledger
                    .observe(
                        stamp(&mut order, T + offset),
                        &value,
                        Fact::Occurrence { coordinate, phase },
                    )
                    .unwrap();
                assert_eq!(row.pair, value.pair().unwrap());
            }
        }
    }
    assert_eq!(ledger.finish(T + 57), Ok(()));
}
