//! Inert source cases. These values are never product observations.
use super::super::InputIntent;
use super::super::timeline::{Disposition, EventId::*};
use super::super::trial_input::{
    FormationRef, QueueRef, SourcePair, SourceProvenance, TrialInputV1,
};
use super::super::trial_ledger::{Arrival, ArrivalKind, FINAL_OFFSET, Origin, Outcome, RawRef};
use super::*;

const T: u64 = 1000;
const EVENTS: [EventId; 5] = [E0, E1, E2, E3, E4];

fn nz(value: u64) -> NonZeroU64 {
    NonZeroU64::new(value).unwrap()
}

fn stamp(order: &mut u64, tick: u64) -> Stamp {
    *order += 1;
    Stamp {
        order: nz(*order),
        tick,
    }
}

fn action(event: EventId, occurrence: u64, kind: AppendKind) -> LocalAction<u32> {
    let carrier = TrialCarrier::Observed(TrialInputV1::new(
        InputIntent {
            epoch: 41,
            sequence: 101 + u64::from(event.source_offset()),
            target_tick: T + u64::from(event.target_offset()),
            action: Action::Move(1),
        },
        SourceProvenance {
            event: event.source_offset(),
            kind,
            pair: SourcePair {
                formation: FormationRef::new(nz(21 + u64::from(event.source_offset()))),
                occurrence: QueueRef::new(nz(occurrence)),
            },
        },
    ));
    LocalAction {
        carrier,
        context: 700,
    }
}

fn replay(leg: Leg, observed_through: u64) -> Result<(), Gap> {
    let mut fixture = GameFixture::<u32, HOST_RETRY_CAPACITY>::new(leg, T).unwrap();
    let mut order = 0;
    let mut previous_collect = CallbackOrder::NoneObserved;
    let mut dispatches = Vec::new();
    for offset in 0..=FINAL_OFFSET {
        let tick = T + offset;
        if let Some(&event) = EVENTS.get(offset as usize) {
            let original = action(event, offset + 1, AppendKind::Original);
            let raw = RawRef(nz(offset + 1));
            let origin = Origin { event, raw };
            fixture
                .observe(
                    stamp(&mut order, tick),
                    &original,
                    Fact::Raw(Arrival {
                        event,
                        raw,
                        kind: ArrivalKind::Original,
                    }),
                )
                .unwrap();
            let outcome = fixture.at_source(
                tick,
                event,
                Source {
                    value: original,
                    available_tick: tick,
                    origin: Some(origin),
                },
                |ledger, source, actual, at| {
                    assert_eq!(at, tick);
                    ledger
                        .observe(
                            stamp(&mut order, tick),
                            &source.value.carrier,
                            Fact::Source(origin),
                        )
                        .unwrap();
                    ledger
                        .observe(
                            stamp(&mut order, tick),
                            &source.value.carrier,
                            Fact::Decision { origin, actual },
                        )
                        .unwrap();
                },
            );
            if leg == Leg::Impaired && event == E2 {
                assert!(matches!(outcome, SourceResult::Dropped(_)));
            } else {
                assert!(matches!(outcome, SourceResult::Retained));
            }
        }

        if leg == Leg::Impaired && offset == 5 {
            let retry = action(E1, 99, AppendKind::Retry);
            let raw = RawRef(nz(6));
            fixture
                .observe(
                    stamp(&mut order, tick),
                    &retry,
                    Fact::Raw(Arrival {
                        event: E1,
                        raw,
                        kind: ArrivalKind::Retry,
                    }),
                )
                .unwrap();
            let retry = fixture.ordinary(retry, false);
            fixture
                .observe(
                    stamp(&mut order, tick),
                    &retry,
                    Fact::RetryDisposed {
                        retry: raw,
                        origin: Origin {
                            event: E1,
                            raw: RawRef(nz(2)),
                        },
                        actual: Outcome::ExcludedRetry,
                    },
                )
                .unwrap();
        }

        let mut due = Vec::new();
        fixture.release_due(
            tick,
            |context| *context,
            |ledger, item| {
                assert_eq!(item.value.context, 700);
                let coordinate = item.coordinate.unwrap();
                for phase in [
                    Phase::Released,
                    Phase::Queued {
                        last_collected: tick - 1,
                    },
                ] {
                    ledger
                        .observe(
                            stamp(&mut order, tick),
                            &item.value.carrier,
                            Fact::Occurrence { coordinate, phase },
                        )
                        .unwrap();
                }
                dispatches.push((offset, item.event, item.copy));
                due.push(item);
            },
        );
        for item in due {
            let callback = stamp(&mut order, tick);
            let checked = fixture.record_collect(
                tick,
                item.value.carrier.intent(),
                Some(callback),
                Some(&item),
            );
            assert_eq!(checked.checked_current, Some(callback.order));
            assert_eq!(checked.prior, previous_collect);
            assert!(checked.release.is_ok());
            previous_collect = CallbackOrder::Observed(callback.order);
            let actual = if item.copy == CopyKind::Copy {
                Outcome::Coalesced
            } else {
                Outcome::Selected
            };
            fixture
                .observe(
                    stamp(&mut order, tick),
                    &item.value,
                    Fact::Occurrence {
                        coordinate: item.coordinate.unwrap(),
                        phase: Phase::Disposed(actual),
                    },
                )
                .unwrap();
        }
    }
    use CopyKind::{Copy, Original};
    let zero = [
        (0, E0, Original),
        (1, E1, Original),
        (2, E2, Original),
        (3, E3, Original),
        (4, E4, Original),
    ];
    let impaired = [
        (5, E1, Original),
        (5, E3, Original),
        (6, E1, Copy),
        (7, E0, Original),
        (8, E0, Copy),
        (13, E4, Original),
    ];
    let expected = if leg == Leg::Zero {
        &zero[..]
    } else {
        &impaired[..]
    };
    assert_eq!(dispatches.as_slice(), expected);
    fixture.finish(observed_through, |_, _, _| panic!("unexpected held value"))
}

#[test]
fn both_local_legs_account_genuine_supplied_phase_facts() {
    assert_eq!(replay(Leg::Zero, T + 57), Ok(()));
    assert_eq!(replay(Leg::Impaired, T + 57), Ok(()));
}

#[test]
fn one_tick_short_is_incomplete() {
    assert!(replay(Leg::Impaired, T + 56).is_err());
}

#[test]
fn actual_retry_cannot_become_an_authored_source() {
    let mut fixture = GameFixture::<u32, HOST_RETRY_CAPACITY>::new(Leg::Zero, T).unwrap();
    let retry = action(E0, 99, AppendKind::Retry);
    let origin = Origin {
        event: E0,
        raw: RawRef(nz(1)),
    };
    let result = fixture.at_source(
        T,
        E0,
        Source {
            value: retry,
            available_tick: T,
            origin: Some(origin),
        },
        |_, _, _: Disposition, _| panic!("retry supplied an authored decision"),
    );
    let SourceResult::Immediate(value) = result else {
        panic!("retry did not remain ordinary")
    };
    assert_eq!(value.carrier.provenance().unwrap().kind, AppendKind::Retry);
    assert_eq!(value.context, 700);
}

#[test]
fn raw_classification_must_match_carrier_even_before_source() {
    let mut fixture = GameFixture::<u32, HOST_RETRY_CAPACITY>::new(Leg::Zero, T).unwrap();
    let retry = action(E0, 99, AppendKind::Retry);
    assert_eq!(
        fixture
            .observe(
                Stamp {
                    order: nz(1),
                    tick: T
                },
                &retry,
                Fact::Raw(Arrival {
                    event: E0,
                    raw: RawRef(nz(1)),
                    kind: ArrivalKind::Original,
                })
            )
            .err(),
        Some(Gap::UnexpectedKey)
    );
}

#[test]
fn actual_callback_with_missing_lineage_remains_distinct() {
    let mut fixture = GameFixture::<u32, HOST_RETRY_CAPACITY>::new(Leg::Zero, T).unwrap();
    let ordinary = action(E0, 1, AppendKind::Original);
    let actual = ordinary.carrier.intent();
    let first = fixture.record_collect(
        T,
        actual,
        Some(Stamp {
            order: nz(10),
            tick: T,
        }),
        None,
    );
    assert_eq!(first.prior, CallbackOrder::NoneObserved);
    assert_eq!(first.checked_current, Some(nz(10)));
    assert!(first.release.is_err());
    let different_tick = fixture.record_collect(
        T + 1,
        actual,
        Some(Stamp {
            order: nz(11),
            tick: T,
        }),
        None,
    );
    assert_eq!(different_tick.prior, CallbackOrder::Observed(nz(10)));
    assert_eq!(different_tick.checked_current, None);
    let next = fixture.record_collect(
        T + 2,
        actual,
        Some(Stamp {
            order: nz(12),
            tick: T + 2,
        }),
        None,
    );
    assert_eq!(next.prior, CallbackOrder::Unavailable);
    assert!(fixture.finish(T + 57, |_, _, _| {}).is_err());
}
