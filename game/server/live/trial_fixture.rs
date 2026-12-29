//! Selected development gameplay fixture at the ordinary Host application boundary.
#![cfg(all(debug_assertions, feature = "gameplay-trial"))]

use std::num::NonZeroU64;

use crate::server::{
    authority::trial_observer::{CallbackValue, OrdinaryContext, observe_collect},
    live::{
        AuthorityFact, CollectedInput, GameplayTrialFact, TrialApplicationStamp, TrialCopy,
        TrialDecision, TrialDisposition, TrialEvent, TrialInput, TrialLeg, TrialObservation,
        TrialRawInput, TrialRawProvenance, TrialRelease, TrialSource, TrialSourcePair,
    },
};
use crate::shared::trial::{
    AppendKind,
    gameplay_fixture::{GameFixture, HOST_RETRY_CAPACITY, LocalAction},
    local_fixture::{Released, Source, SourceResult},
    timeline::{CopyKind, Disposition, EventId, Leg},
    trial_ledger::{
        Arrival, ArrivalKind, Fact, Gap, Origin, Outcome, Phase, RawRef, Stamp, TrialLedger,
    },
};

type OwnedAction = LocalAction<OrdinaryContext>;
type OwnedRelease = Released<OwnedAction>;
type Ledger = TrialLedger<HOST_RETRY_CAPACITY>;

pub(in crate::server) struct RawAction {
    action: OwnedAction,
    raw: Option<RawRef>,
    available_tick: u64,
    player: Option<u64>,
}

impl RawAction {
    pub(in crate::server) fn ordinary_value(&self) -> &OwnedAction {
        &self.action
    }

    pub(in crate::server) fn into_ordinary(self) -> OwnedAction {
        self.action
    }
}

pub(in crate::server) struct ReleasedAction {
    leg: Leg,
    item: OwnedRelease,
    witnessed: Option<TrialRelease>,
}

impl ReleasedAction {
    pub(in crate::server) fn ordinary_value(&self) -> &OwnedAction {
        &self.item.value
    }

    pub(in crate::server) fn into_ordinary(self) -> OwnedAction {
        self.item.value
    }

    /// For an actual queue observation made during the ordinary dispatch callback.
    pub(in crate::server) fn queued_during_dispatch(
        &self,
        ledger: &mut Ledger,
        stamp: Stamp,
        last_collected: u64,
        emit: &mut dyn FnMut(AuthorityFact),
    ) {
        let (Some(release), Some(coordinate)) = (self.witnessed, self.item.coordinate) else {
            ledger.observation_lost();
            return;
        };
        if ledger
            .observe(
                stamp,
                &self.item.value.carrier,
                Fact::Occurrence {
                    coordinate,
                    phase: Phase::Queued { last_collected },
                },
            )
            .is_ok()
        {
            emit(fact(
                self.leg,
                Some(stamp),
                TrialObservation::Queued {
                    release,
                    queue_tick: stamp.tick,
                    last_collected_tick: last_collected,
                },
            ));
        }
    }
}

pub(in crate::server) struct HostTrial {
    leg: Leg,
    fixture: GameFixture<OrdinaryContext, HOST_RETRY_CAPACITY>,
    sources: [Option<TrialSource>; 5],
}

impl HostTrial {
    pub(in crate::server) fn new(leg: Leg, segment_tick: u64) -> Result<Self, Gap> {
        Ok(Self {
            leg,
            fixture: GameFixture::new(leg, segment_tick)?,
            sources: [None; 5],
        })
    }

    /// Record every actual trial movement occurrence before consuming the owned value.
    /// Setup Take stays in the separate ordinary setup path.
    pub(in crate::server) fn record_raw(
        &mut self,
        action: OwnedAction,
        ordinal: Option<NonZeroU64>,
        available_tick: u64,
        player: Option<u64>,
        stamp: Option<Stamp>,
        emit: &mut impl FnMut(AuthorityFact),
    ) -> RawAction {
        let stamp = stamp.filter(|stamp| stamp.tick == available_tick);
        let raw = ordinal.map(RawRef);
        let source = action.carrier.provenance();
        if let Some(arrival_ordinal) = ordinal {
            let intent = action.carrier.intent();
            emit(fact(
                self.leg,
                stamp,
                TrialObservation::RawArrival {
                    arrival_ordinal,
                    arrival_tick: available_tick,
                    observed: TrialRawInput {
                        peer: Some(action.context.peer),
                        player,
                        epoch: intent.epoch,
                        input_sequence: intent.sequence,
                        target_tick: intent.target_tick,
                        action: intent.action,
                    },
                    provenance: source.and_then(TrialRawProvenance::from_shared),
                },
            ));
        }
        if let Some(((stamp, raw), source)) = stamp.zip(raw).zip(source)
            && let Some(event) = event_id(source.event)
        {
            let kind = match source.kind {
                AppendKind::Original => ArrivalKind::Original,
                AppendKind::Retry => ArrivalKind::Retry,
            };
            let _ = self
                .fixture
                .observe(stamp, &action, Fact::Raw(Arrival { event, raw, kind }));
        } else {
            self.fixture.observation_unavailable();
        }
        RawAction {
            action,
            raw,
            available_tick,
            player,
        }
    }

    /// Invoke only for an independently recognized authored original at its actual slot.
    /// The timestamp callback supplies an actual distinct observation for each phase.
    pub(in crate::server) fn at_source(
        &mut self,
        event: EventId,
        tick: u64,
        raw: RawAction,
        mut stamp: impl FnMut() -> Option<Stamp>,
        emit: &mut impl FnMut(AuthorityFact),
    ) -> SourceResult<OwnedAction> {
        let input = observed_input(&raw.action, raw.player, event, AppendKind::Original);
        let origin = raw.raw.map(|raw| Origin { event, raw });
        let leg = self.leg;
        let slot = &mut self.sources[usize::from(event.source_offset())];
        self.fixture.at_source(
            tick,
            event,
            Source {
                value: raw.action,
                available_tick: raw.available_tick,
                origin,
            },
            |ledger, source, decision, observed_tick| {
                let (Some(origin), Some(input)) = (source.origin, input) else {
                    ledger.observation_lost();
                    return;
                };
                let witness = TrialSource {
                    input,
                    original_arrival_ordinal: origin.raw.0.get(),
                    available_tick: source.available_tick,
                    source_tick: observed_tick,
                };
                let Some(at) = stamp().filter(|at| at.tick == observed_tick) else {
                    ledger.observation_lost();
                    return;
                };
                if ledger
                    .observe(at, &source.value.carrier, Fact::Source(origin))
                    .is_err()
                {
                    return;
                }
                emit(fact(leg, Some(at), TrialObservation::SourceSlot(witness)));
                let Some(at) = stamp().filter(|at| at.tick == observed_tick) else {
                    ledger.observation_lost();
                    return;
                };
                if ledger
                    .observe(
                        at,
                        &source.value.carrier,
                        Fact::Decision {
                            origin,
                            actual: decision,
                        },
                    )
                    .is_ok()
                {
                    let decision = match decision {
                        Disposition::Retain => TrialDecision::Retained,
                        Disposition::Drop => TrialDecision::Dropped,
                    };
                    emit(fact(
                        leg,
                        Some(at),
                        TrialObservation::Decision {
                            source: witness,
                            decision_tick: observed_tick,
                            decision,
                        },
                    ));
                    *slot = Some(witness);
                }
            },
        )
    }

    /// Forward every actual owned dispatch, even when its evidence is unavailable.
    pub(in crate::server) fn release_due(
        &mut self,
        tick: u64,
        mut stamp: impl FnMut() -> Option<Stamp>,
        emit: &mut impl FnMut(AuthorityFact),
        mut dispatch: impl FnMut(&mut Ledger, ReleasedAction, &mut dyn FnMut(AuthorityFact)),
    ) {
        let leg = self.leg;
        let sources = &self.sources;
        self.fixture.release_due(
            tick,
            |context| *context,
            |ledger, item| {
                let witnessed = (|| {
                    let coordinate = item.coordinate?;
                    let source = sources[usize::from(item.event.source_offset())]?;
                    if source.original_arrival_ordinal != coordinate.origin.raw.0.get()
                        || source.source_tick != item.source_tick
                        || source.available_tick != item.available_tick
                    {
                        return None;
                    }
                    let at = stamp().filter(|at| at.tick == item.actual_release_tick)?;
                    ledger
                        .observe(
                            at,
                            &item.value.carrier,
                            Fact::Occurrence {
                                coordinate,
                                phase: Phase::Released,
                            },
                        )
                        .ok()?;
                    let release = TrialRelease {
                        source,
                        release_ordinal: item.ordinal,
                        copy: match item.copy {
                            CopyKind::Original => TrialCopy::Original,
                            CopyKind::Copy => TrialCopy::AuthoredCopy,
                        },
                        planned_release_tick: item.planned_tick,
                        actual_release_tick: item.actual_release_tick,
                    };
                    emit(fact(
                        leg,
                        Some(at),
                        TrialObservation::ScheduledRelease(release),
                    ));
                    Some(release)
                })();
                if witnessed.is_none() {
                    ledger.observation_lost();
                }
                dispatch(
                    ledger,
                    ReleasedAction {
                        leg,
                        item,
                        witnessed,
                    },
                    emit,
                );
            },
        );
    }

    /// Borrow the exact callback value. Use the returned fact in place of the standalone native row.
    pub(in crate::server) fn record_collect(
        &mut self,
        value: CallbackValue<'_>,
        actual_tick: u64,
        stamp: Option<Stamp>,
        source: Option<CollectedInput>,
    ) -> AuthorityFact {
        observe_collect(
            &mut self.fixture,
            self.leg,
            value,
            actual_tick,
            stamp,
            source,
        )
        .into_fact()
    }

    /// This handle is borrow-only and only the genuine callback owner invokes record_collect.
    pub(in crate::server) fn released_callback(value: &ReleasedAction) -> CallbackValue<'_> {
        CallbackValue::Released(&value.item)
    }

    pub(in crate::server) fn record_queue(
        &mut self,
        value: &ReleasedAction,
        stamp: Stamp,
        last_collected: u64,
        emit: &mut impl FnMut(AuthorityFact),
    ) {
        let (Some(release), Some(coordinate)) = (value.witnessed, value.item.coordinate) else {
            self.fixture.observation_unavailable();
            return;
        };
        if self
            .fixture
            .observe(
                stamp,
                &value.item.value,
                Fact::Occurrence {
                    coordinate,
                    phase: Phase::Queued { last_collected },
                },
            )
            .is_ok()
        {
            emit(fact(
                self.leg,
                Some(stamp),
                TrialObservation::Queued {
                    release,
                    queue_tick: stamp.tick,
                    last_collected_tick: last_collected,
                },
            ));
        }
    }

    pub(in crate::server) fn record_disposition(
        &mut self,
        value: &ReleasedAction,
        stamp: Stamp,
        outcome: Outcome,
        emit: &mut impl FnMut(AuthorityFact),
    ) {
        let (Some(release), Some(coordinate)) = (value.witnessed, value.item.coordinate) else {
            self.fixture.observation_unavailable();
            return;
        };
        if self
            .fixture
            .observe(
                stamp,
                &value.item.value,
                Fact::Occurrence {
                    coordinate,
                    phase: Phase::Disposed(outcome),
                },
            )
            .is_ok()
        {
            emit(fact(
                self.leg,
                Some(stamp),
                TrialObservation::QueueDisposition {
                    release,
                    disposition_tick: stamp.tick,
                    disposition: disposition(outcome),
                },
            ));
        }
    }

    /// Observe the original branch's real retry outcome before releasing its owned value.
    pub(in crate::server) fn record_retry_disposition(
        &mut self,
        raw: &RawAction,
        origin: Origin,
        stamp: Stamp,
        outcome: Outcome,
        emit: &mut impl FnMut(AuthorityFact),
    ) {
        let (Some(retry), Some(input)) = (
            raw.raw,
            observed_input(&raw.action, raw.player, origin.event, AppendKind::Retry),
        ) else {
            self.fixture.observation_unavailable();
            return;
        };
        if self
            .fixture
            .observe(
                stamp,
                &raw.action,
                Fact::RetryDisposed {
                    retry,
                    origin,
                    actual: outcome,
                },
            )
            .is_ok()
        {
            emit(fact(
                self.leg,
                Some(stamp),
                TrialObservation::RetryDisposition {
                    input,
                    arrival_ordinal: retry.0.get(),
                    original_arrival_ordinal: origin.raw.0.get(),
                    disposition_tick: stamp.tick,
                    disposition: disposition(outcome),
                },
            ));
        }
    }

    pub(in crate::server) fn observation_unavailable(&mut self) {
        self.fixture.observation_unavailable();
    }

    pub(super) fn completion(&self, independently_observed_tick: u64) -> Result<(), Gap> {
        self.fixture.completion(independently_observed_tick)
    }

    pub(in crate::server) fn finish(
        self,
        independently_observed_tick: u64,
        cancel: impl FnMut(Source<OwnedAction>, u64, CopyKind),
    ) -> Result<(), Gap> {
        self.fixture.finish(independently_observed_tick, cancel)
    }
}

fn fact(leg: Leg, stamp: Option<Stamp>, observation: TrialObservation) -> AuthorityFact {
    AuthorityFact::GameplayTrial(GameplayTrialFact {
        leg: match leg {
            Leg::Zero => TrialLeg::Zero,
            Leg::Impaired => TrialLeg::Impaired,
        },
        stamp: stamp.map(|stamp| TrialApplicationStamp {
            order: stamp.order,
            tick: stamp.tick,
        }),
        observation,
    })
}

fn event_id(event: u8) -> Option<EventId> {
    [
        EventId::E0,
        EventId::E1,
        EventId::E2,
        EventId::E3,
        EventId::E4,
    ]
    .get(usize::from(event))
    .copied()
}

fn observed_input(
    action: &OwnedAction,
    player: Option<u64>,
    event: EventId,
    kind: AppendKind,
) -> Option<TrialInput> {
    let source = action.carrier.provenance()?;
    if source.event != event.source_offset() || source.kind != kind {
        return None;
    }
    let intent = action.carrier.intent();
    Some(TrialInput {
        event: match event {
            EventId::E0 => TrialEvent::E0,
            EventId::E1 => TrialEvent::E1,
            EventId::E2 => TrialEvent::E2,
            EventId::E3 => TrialEvent::E3,
            EventId::E4 => TrialEvent::E4,
        },
        pair: TrialSourcePair {
            formation: source.pair.formation.as_nonzero(),
            occurrence: source.pair.occurrence.as_nonzero(),
        },
        peer: action.context.peer,
        player: player?,
        epoch: intent.epoch,
        input_sequence: intent.sequence,
        target_tick: intent.target_tick,
        action: intent.action,
    })
}

fn disposition(outcome: Outcome) -> TrialDisposition {
    match outcome {
        Outcome::ExcludedRetry => TrialDisposition::ExcludedRetry,
        Outcome::Selected => TrialDisposition::Selected,
        Outcome::Coalesced => TrialDisposition::Coalesced,
        Outcome::Refused => TrialDisposition::Refused,
        Outcome::Cancelled => TrialDisposition::Cancelled,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shared::{
        networking::{Action, InputIntent},
        trial::TrialCarrier,
    };
    use bevy::prelude::Entity;

    fn unpaired() -> OwnedAction {
        LocalAction {
            carrier: TrialCarrier::EvidenceUnavailable(InputIntent {
                epoch: 7,
                sequence: 3,
                target_tick: 1012,
                action: Action::Move(1),
            }),
            context: OrdinaryContext {
                peer: Entity::from_bits(1),
                reliable: false,
            },
        }
    }

    #[test]
    fn unavailable_raw_keeps_actual_owned_input_and_callback() {
        let mut host = HostTrial::new(Leg::Zero, 1000).unwrap();
        let mut rows = Vec::new();
        let original = unpaired();
        let expected = *original.carrier.intent();
        let raw = host.record_raw(
            original,
            NonZeroU64::new(11),
            999,
            Some(8),
            None,
            &mut |row| rows.push(row),
        );
        assert!(matches!(
            rows.as_slice(),
            [AuthorityFact::GameplayTrial(GameplayTrialFact {
                observation: TrialObservation::RawArrival {
                    provenance: None,
                    ..
                },
                ..
            })]
        ));
        let callback = host.record_collect(
            CallbackValue::Immediate(raw.ordinary_value()),
            1012,
            None,
            None,
        );
        assert!(matches!(callback, AuthorityFact::GameplayTrialCollected(_)));
        assert_eq!(*raw.into_ordinary().carrier.intent(), expected);
    }

    #[test]
    fn missing_observation_does_not_suppress_authored_release() {
        let mut host = HostTrial::new(Leg::Zero, 1000).unwrap();
        let action = unpaired();
        let expected = *action.carrier.intent();
        let raw = host.record_raw(action, None, 999, None, None, &mut |_| {});
        assert!(matches!(
            host.at_source(EventId::E0, 1000, raw, || None, &mut |_| {}),
            SourceResult::Retained
        ));
        let mut count = 0;
        host.release_due(
            1000,
            || None,
            &mut |_| {},
            |_, release, _| {
                count += 1;
                assert!(release.witnessed.is_none());
                assert_eq!(*release.into_ordinary().carrier.intent(), expected);
            },
        );
        assert_eq!(count, 1);
        assert!(host.finish(1057, |_, _, _| {}).is_err());
    }
}
