//! Local evidence accounting for the two explicitly selected gameplay trials.
#![cfg(debug_assertions)]

use std::num::NonZeroU64;

use super::carrier::TrialCarrier;
use super::occurrence::AppendKind;
use super::timeline::{CopyKind, Disposition, EventId, Leg, Tick, timeline};
use super::trial_input::{SourcePair, SourceProvenance};
use super::{Action, InputIntent};

pub(crate) const FINAL_OFFSET: u64 = 57;
const ORIGINALS: usize = 5;
const MAX_RELEASES: usize = 6;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct RawRef(pub(crate) NonZeroU64);

/// Application observation order, never the native SV30 writer sequence.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Stamp {
    pub(crate) order: NonZeroU64,
    pub(crate) tick: u64,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum ArrivalKind {
    Original,
    Retry,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Arrival {
    pub(crate) event: EventId,
    pub(crate) raw: RawRef,
    pub(crate) kind: ArrivalKind,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Origin {
    pub(crate) event: EventId,
    pub(crate) raw: RawRef,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Coordinate {
    pub(crate) origin: Origin,
    pub(crate) ordinal: u8,
    pub(crate) copy: CopyKind,
    pub(crate) planned_tick: u64,
}

/// Values supplied by the actual branch, not inferred from the schedule.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Outcome {
    ExcludedRetry,
    Selected,
    Coalesced,
    Refused,
    Cancelled,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Phase {
    Released,
    Queued { last_collected: u64 },
    Collected,
    Disposed(Outcome),
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Ord, PartialOrd)]
enum Stage {
    Release,
    Queue,
    Collect,
    Disposal,
}

impl Phase {
    fn stage(self) -> Stage {
        match self {
            Self::Released => Stage::Release,
            Self::Queued { .. } => Stage::Queue,
            Self::Collected => Stage::Collect,
            Self::Disposed(_) => Stage::Disposal,
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Fact {
    Raw(Arrival),
    Source(Origin),
    CancelledUnreleased(Origin),
    Decision {
        origin: Origin,
        actual: Disposition,
    },
    RetryDisposed {
        retry: RawRef,
        origin: Origin,
        actual: Outcome,
    },
    Occurrence {
        coordinate: Coordinate,
        phase: Phase,
    },
}

#[derive(Clone, Copy)]
pub(crate) struct ObservedRow {
    pub(crate) leg: Leg,
    pub(crate) stamp: Stamp,
    pub(crate) pair: SourcePair,
    pub(crate) intent: InputIntent,
    pub(crate) fact: Fact,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Gap {
    InvalidAnchor,
    ClockOrOrder,
    MissingPair,
    MissingOriginal,
    UnexpectedKey,
    ReusedArrival,
    RetryCapacity,
    Source,
    Decision,
    Release,
    Phase,
    RetryDisposition,
    ObserverLoss,
    LifecycleEnded,
    Incomplete,
}

#[derive(Clone, Copy)]
struct Value {
    pair: SourcePair,
    intent: InputIntent,
}

impl Value {
    fn matches(self, other: Self) -> bool {
        self.pair == other.pair && self.intent == other.intent
    }
}

#[derive(Clone, Copy)]
struct Original {
    raw: RawRef,
    value: Value,
    available: bool,
    decision: Option<Disposition>,
    cancelled: bool,
}

#[derive(Clone, Copy)]
struct Retry {
    raw: RawRef,
    origin: Origin,
    value: Value,
    disposed: bool,
}

/// The caller chooses the finite retry capacity independently. Overflow loses
/// proof and cannot change how the caller handles its unchanged input.
pub(crate) struct TrialLedger<const RETRIES: usize> {
    leg: Leg,
    anchor: u64,
    final_tick: u64,
    originals: [Option<Original>; ORIGINALS],
    retries: [Option<Retry>; RETRIES],
    stages: [Option<Stage>; MAX_RELEASES],
    previous: Option<Stamp>,
    previous_raw: Option<RawRef>,
    first_gap: Option<Gap>,
    ended: bool,
}

impl<const RETRIES: usize> TrialLedger<RETRIES> {
    pub(crate) fn new(leg: Leg, anchor: u64) -> Result<Self, Gap> {
        let final_tick = anchor.checked_add(FINAL_OFFSET).ok_or(Gap::InvalidAnchor)?;
        if anchor <= 4 {
            return Err(Gap::InvalidAnchor);
        }
        Ok(Self {
            leg,
            anchor,
            final_tick,
            originals: [None; ORIGINALS],
            retries: [None; RETRIES],
            stages: [None; MAX_RELEASES],
            previous: None,
            previous_raw: None,
            first_gap: None,
            ended: false,
        })
    }

    /// The authored plan is independent of evidence loss or observation order.
    pub(crate) fn plan_at(&self, tick: u64) -> Option<&'static Tick> {
        let offset = tick.checked_sub(self.anchor)?;
        timeline(self.leg)
            .iter()
            .find(|row| u64::from(row.offset) == offset)
    }

    pub(crate) fn observe(
        &mut self,
        stamp: Stamp,
        carrier: &TrialCarrier,
        fact: Fact,
    ) -> Result<ObservedRow, Gap> {
        let row = self.record(stamp, carrier, fact);
        if let Err(gap) = row {
            self.first_gap.get_or_insert(gap);
        }
        row
    }

    pub(crate) fn observation_lost(&mut self) {
        self.first_gap.get_or_insert(Gap::ObserverLoss);
    }

    /// Called for actual lifecycle closure. The application owns the disposition
    /// of any held items. This ledger neither reroutes nor releases them.
    pub(crate) fn lifecycle_ended(&mut self) {
        self.ended = true;
        self.first_gap.get_or_insert(Gap::LifecycleEnded);
    }

    /// Local ledger closure only. QA20 still verifies actual authority, worker,
    /// cue and recipient evidence, every outcome and terminal capture closure.
    pub(crate) fn finish(self, observed_through: u64) -> Result<(), Gap> {
        self.completion(observed_through)
    }

    pub(crate) fn completion(&self, observed_through: u64) -> Result<(), Gap> {
        if let Some(gap) = self.first_gap {
            return Err(gap);
        }
        let required = timeline(self.leg)
            .iter()
            .map(|row| row.releases.len())
            .sum::<usize>();
        if observed_through < self.final_tick
            || self
                .originals
                .iter()
                .any(|item| item.is_none_or(|item| item.decision.is_none()))
            || self.retries.iter().flatten().any(|retry| !retry.disposed)
            || self.stages[..required]
                .iter()
                .any(|stage| *stage != Some(Stage::Disposal))
        {
            return Err(Gap::Incomplete);
        }
        Ok(())
    }

    fn record(
        &mut self,
        stamp: Stamp,
        carrier: &TrialCarrier,
        fact: Fact,
    ) -> Result<ObservedRow, Gap> {
        if self.ended {
            return Err(Gap::LifecycleEnded);
        }
        if stamp.tick > self.final_tick
            || self
                .previous
                .is_some_and(|last| stamp.order <= last.order || stamp.tick < last.tick)
        {
            return Err(Gap::ClockOrOrder);
        }
        self.previous = Some(stamp);
        let provenance = carrier.provenance().ok_or(Gap::MissingPair)?;
        let value = Value {
            pair: provenance.pair,
            intent: *carrier.intent(),
        };
        match fact {
            Fact::Raw(arrival) => self.raw(arrival, stamp, value, provenance)?,
            Fact::Source(origin) => self.source(origin, stamp, value, None)?,
            Fact::CancelledUnreleased(origin) => self.cancel_unreleased(origin, value)?,
            Fact::Decision { origin, actual } => self.source(origin, stamp, value, Some(actual))?,
            Fact::RetryDisposed { retry, origin, .. } => {
                self.retry_disposed(retry, origin, value)?
            }
            Fact::Occurrence { coordinate, phase } => {
                self.occurrence(coordinate, phase, stamp, value)?
            }
        }
        Ok(ObservedRow {
            leg: self.leg,
            stamp,
            pair: value.pair,
            intent: value.intent,
            fact,
        })
    }

    fn raw(
        &mut self,
        arrival: Arrival,
        stamp: Stamp,
        value: Value,
        provenance: SourceProvenance,
    ) -> Result<(), Gap> {
        let expected_kind = match arrival.kind {
            ArrivalKind::Original => AppendKind::Original,
            ArrivalKind::Retry => AppendKind::Retry,
        };
        if provenance.event != arrival.event.source_offset() || provenance.kind != expected_kind {
            return Err(Gap::UnexpectedKey);
        }
        if self
            .previous_raw
            .is_some_and(|last| arrival.raw.0 <= last.0)
        {
            return Err(Gap::ReusedArrival);
        }
        self.previous_raw = Some(arrival.raw);
        let target = self.anchor + u64::from(arrival.event.target_offset());
        if value.intent.action != Action::Move(1) || value.intent.target_tick != target {
            return Err(Gap::UnexpectedKey);
        }

        let index = usize::from(arrival.event.source_offset());
        let reused_occurrence = self
            .originals
            .iter()
            .flatten()
            .any(|item| item.value.pair.occurrence == value.pair.occurrence)
            || self
                .retries
                .iter()
                .flatten()
                .any(|item| item.value.pair.occurrence == value.pair.occurrence);
        if reused_occurrence {
            return Err(Gap::ReusedArrival);
        }
        match arrival.kind {
            ArrivalKind::Original => {
                if stamp.tick > self.anchor + u64::from(arrival.event.source_offset()) {
                    return Err(Gap::Source);
                }
                if self.originals[index].is_some()
                    || self
                        .originals
                        .iter()
                        .flatten()
                        .any(|item| item.value.pair.formation == value.pair.formation)
                {
                    return Err(Gap::ReusedArrival);
                }
                self.originals[index] = Some(Original {
                    raw: arrival.raw,
                    value,
                    available: false,
                    decision: None,
                    cancelled: false,
                });
            }
            ArrivalKind::Retry => {
                let original = self.originals[index].ok_or(Gap::MissingOriginal)?;
                if original.value.pair.formation != value.pair.formation
                    || original.value.intent != value.intent
                {
                    return Err(Gap::UnexpectedKey);
                }
                let free = self
                    .retries
                    .iter_mut()
                    .find(|cell| cell.is_none())
                    .ok_or(Gap::RetryCapacity)?;
                *free = Some(Retry {
                    raw: arrival.raw,
                    origin: Origin {
                        event: arrival.event,
                        raw: original.raw,
                    },
                    value,
                    disposed: false,
                });
            }
        }
        Ok(())
    }

    fn original(&self, origin: Origin, value: Value) -> Result<Original, Gap> {
        let index = usize::from(origin.event.source_offset());
        let item = self.originals[index].ok_or(Gap::MissingOriginal)?;
        if item.raw != origin.raw || !item.value.matches(value) {
            return Err(Gap::UnexpectedKey);
        }
        Ok(item)
    }

    fn source(
        &mut self,
        origin: Origin,
        stamp: Stamp,
        value: Value,
        decision: Option<Disposition>,
    ) -> Result<(), Gap> {
        let authored = self
            .plan_at(stamp.tick)
            .and_then(|row| row.source)
            .ok_or(Gap::Source)?;
        if authored.event != origin.event {
            return Err(Gap::Source);
        }
        let mut item = self.original(origin, value)?;
        match decision {
            None if !item.available && !item.cancelled => item.available = true,
            Some(actual) if item.available && item.decision.is_none() && !item.cancelled => {
                item.decision = Some(actual);
                if actual != authored.disposition {
                    self.first_gap.get_or_insert(Gap::Decision);
                }
            }
            _ => {
                return Err(if decision.is_some() {
                    Gap::Decision
                } else {
                    Gap::Source
                });
            }
        }
        self.originals[usize::from(origin.event.source_offset())] = Some(item);
        Ok(())
    }

    fn cancel_unreleased(&mut self, origin: Origin, value: Value) -> Result<(), Gap> {
        let mut item = self.original(origin, value)?;
        let had_release = timeline(self.leg)
            .iter()
            .flat_map(|row| row.releases)
            .any(|release| {
                release.event == origin.event && self.stages[usize::from(release.ordinal)].is_some()
            });
        if item.cancelled || had_release || item.decision == Some(Disposition::Drop) {
            return Err(Gap::Phase);
        }
        item.cancelled = true;
        self.originals[usize::from(origin.event.source_offset())] = Some(item);
        self.first_gap.get_or_insert(Gap::LifecycleEnded);
        Ok(())
    }

    fn retry_disposed(&mut self, raw: RawRef, origin: Origin, value: Value) -> Result<(), Gap> {
        let retry = self
            .retries
            .iter_mut()
            .flatten()
            .find(|retry| retry.raw == raw)
            .ok_or(Gap::RetryDisposition)?;
        if retry.disposed || retry.origin != origin || !retry.value.matches(value) {
            return Err(Gap::RetryDisposition);
        }
        retry.disposed = true;
        Ok(())
    }

    fn occurrence(
        &mut self,
        coordinate: Coordinate,
        phase: Phase,
        stamp: Stamp,
        value: Value,
    ) -> Result<(), Gap> {
        let authored = self.plan_at(coordinate.planned_tick).ok_or(Gap::Release)?;
        let matching = authored.releases.iter().any(|release| {
            release.ordinal == coordinate.ordinal
                && release.event == coordinate.origin.event
                && release.kind == coordinate.copy
        });
        if !matching {
            return Err(Gap::Release);
        }
        let original = self.original(coordinate.origin, value)?;
        if original.cancelled || original.decision != Some(Disposition::Retain) {
            return Err(Gap::Decision);
        }

        let index = usize::from(coordinate.ordinal);
        let stage = phase.stage();
        let previous = self.stages[index];
        let phase_matches = match phase {
            Phase::Released => previous.is_none() && stamp.tick == coordinate.planned_tick,
            Phase::Queued { .. } => {
                previous == Some(Stage::Release) && stamp.tick == coordinate.planned_tick
            }
            Phase::Collected => {
                previous == Some(Stage::Queue)
                    && stamp.tick >= coordinate.planned_tick
                    && stamp.tick <= original.value.intent.target_tick
            }
            Phase::Disposed(Outcome::Cancelled) => previous.is_some_and(|at| at < Stage::Disposal),
            Phase::Disposed(_) => previous == Some(Stage::Collect),
        };
        if !phase_matches {
            return Err(Gap::Phase);
        }
        // A later release can settle first on its actual duplicate or target tick.
        // Its own Collect and the global observation order still apply.
        if phase == Phase::Disposed(Outcome::Cancelled) {
            self.first_gap.get_or_insert(Gap::LifecycleEnded);
        } else if stage != Stage::Disposal
            && index > 0
            && self.stages[index - 1].is_none_or(|prior| prior < stage)
        {
            return Err(Gap::Phase);
        }
        self.stages[index] = Some(stage);
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::super::trial_input::{FormationRef, QueueRef, TrialInputV1};
    use super::*;

    const T: u64 = 1000;
    const EVENTS: [EventId; 5] = [
        EventId::E0,
        EventId::E1,
        EventId::E2,
        EventId::E3,
        EventId::E4,
    ];

    fn number(n: u64) -> NonZeroU64 {
        NonZeroU64::new(n).unwrap()
    }

    fn intent(event: EventId) -> InputIntent {
        InputIntent {
            epoch: 41,
            sequence: 50 + u64::from(event.source_offset()),
            target_tick: T + u64::from(event.source_offset()) + 12,
            action: Action::Move(1),
        }
    }

    fn carrier_with_kind(event: EventId, occurrence: u64, kind: AppendKind) -> TrialCarrier {
        TrialCarrier::Observed(TrialInputV1::new(
            intent(event),
            SourceProvenance {
                event: event.source_offset(),
                kind,
                pair: SourcePair {
                    formation: FormationRef::new(number(1 + u64::from(event.source_offset()))),
                    occurrence: QueueRef::new(number(occurrence)),
                },
            },
        ))
    }

    fn carrier(event: EventId, occurrence: u64) -> TrialCarrier {
        carrier_with_kind(event, occurrence, AppendKind::Original)
    }

    fn origin(event: EventId) -> Origin {
        Origin {
            event,
            raw: RawRef(number(1 + u64::from(event.source_offset()))),
        }
    }

    fn stamp(order: &mut u64, tick: u64) -> Stamp {
        *order += 1;
        Stamp {
            order: number(*order),
            tick,
        }
    }

    fn source<const N: usize>(
        ledger: &mut TrialLedger<N>,
        order: &mut u64,
        event: EventId,
        value: &TrialCarrier,
        decision: Disposition,
    ) {
        let tick = T + u64::from(event.source_offset());
        let source = origin(event);
        for fact in [
            Fact::Raw(Arrival {
                event,
                raw: source.raw,
                kind: ArrivalKind::Original,
            }),
            Fact::Source(source),
            Fact::Decision {
                origin: source,
                actual: decision,
            },
        ] {
            ledger.observe(stamp(order, tick), value, fact).unwrap();
        }
    }

    fn full_occurrence<const N: usize>(
        ledger: &mut TrialLedger<N>,
        order: &mut u64,
        coordinate: Coordinate,
        value: &TrialCarrier,
        outcome: Outcome,
    ) {
        let tick = coordinate.planned_tick;
        for phase in [
            Phase::Released,
            Phase::Queued {
                last_collected: tick - 1,
            },
            Phase::Collected,
            Phase::Disposed(outcome),
        ] {
            let fact = Fact::Occurrence { coordinate, phase };
            let row = ledger.observe(stamp(order, tick), value, fact).unwrap();
            assert_eq!(row.pair, value.pair().unwrap());
            assert_eq!(row.fact, fact);
        }
    }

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
}
