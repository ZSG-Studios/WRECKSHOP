//! Passive projection at the selected developer game's existing Collect callback.
#![cfg(all(debug_assertions, feature = "gameplay-trial"))]

use std::num::NonZeroU64;

use bevy::prelude::Entity;

use crate::server::live::{
    AuthorityFact, CollectedInput, TrialCallbackProvenance, TrialCollectedInput, TrialCollection,
    TrialCopy, TrialEvent, TrialInput, TrialLeg, TrialPriorCallback, TrialRelease, TrialSource,
    TrialSourcePair,
};
use crate::shared::{
    networking::ReceivedInput,
    trial::{
        AppendKind, GameplayInput,
        gameplay_fixture::{GameFixture, HOST_RETRY_CAPACITY, LocalAction},
        local_fixture::{CallbackOrder, Released},
        timeline::{CopyKind, EventId, Leg},
        trial_ledger::{Fact, ObservedRow, Phase, Stamp},
    },
};

/// Retained by the selected application with the same received game value.
/// Never reconstructed by matching an action or a nearby callback.
#[derive(Clone, Copy)]
pub(in crate::server) struct OrdinaryContext {
    pub peer: Entity,
    pub reliable: bool,
}

/// The actual selected app variant is preserved, never inferred from an action
/// or from the availability of an observation pair. No action is performed here.
pub(in crate::server) enum ApplicationInput {
    Setup(ReceivedInput),
    Motion(AppendKind, LocalAction<OrdinaryContext>),
}

pub(in crate::server) fn from_application(
    value: GameplayInput,
    context: OrdinaryContext,
) -> ApplicationInput {
    match value {
        GameplayInput::Setup(input) => ApplicationInput::Setup(ReceivedInput {
            peer: context.peer,
            input,
            reliable: context.reliable,
        }),
        GameplayInput::Motion(kind, carrier) => {
            ApplicationInput::Motion(kind, LocalAction { carrier, context })
        }
    }
}

/// The real setup callback uses its original native observation, not the trial
/// motion ledger. Call only where that original callback would emit its fact.
/// The source must be the actual DB70 allocation at this same callback.
pub(in crate::server) fn observe_setup_collect(
    value: &ReceivedInput,
    actual_tick: u64,
    source: Option<CollectedInput>,
) -> AuthorityFact {
    AuthorityFact::HostInputCollected {
        peer: value.peer,
        epoch: value.input.epoch,
        input_sequence: value.input.sequence,
        target_tick: value.input.target_tick,
        collected_tick: actual_tick,
        source,
    }
}
/// Borrow the actual consumed item, rather than supplying a separate payload
/// and a possibly unrelated evidence handle. Immediate includes missing proof.
pub(in crate::server) enum CallbackValue<'a> {
    Released(&'a Released<LocalAction<OrdinaryContext>>),
    Immediate(&'a LocalAction<OrdinaryContext>),
}
impl CallbackValue<'_> {
    fn action(&self) -> &LocalAction<OrdinaryContext> {
        match self {
            Self::Released(item) => &item.value,
            Self::Immediate(value) => value,
        }
    }
    pub(in crate::server) fn ordinary(&self) -> ReceivedInput {
        let value = self.action();
        ReceivedInput {
            peer: value.context.peer,
            input: *value.carrier.intent(),
            reliable: value.context.reliable,
        }
    }
    fn released(&self) -> Option<&Released<LocalAction<OrdinaryContext>>> {
        match self {
            Self::Released(item) => Some(item),
            Self::Immediate(_) => None,
        }
    }
}

/// One passive callback record. Not Copy: consume once into the paired fact.
/// No callbackRef is assigned here; the successful native writer owns it.
pub(in crate::server) struct CallbackRecord {
    leg: TrialLeg,
    current: Option<NonZeroU64>,
    prior: TrialPriorCallback,
    provenance: TrialCallbackProvenance,
    observed: TrialCollectedInput,
}
impl CallbackRecord {
    pub(in crate::server) fn into_fact(self) -> AuthorityFact {
        AuthorityFact::GameplayTrialCollected(TrialCollection::observed(
            self.leg,
            self.current,
            self.prior,
            self.provenance,
            self.observed,
        ))
    }
}

/// Call once at the actual ordinary Collect, using its actual clock and raw
/// DB70 source. This never admits, selects, acknowledges or performs an action.
/// The caller still follows the unchanged ordinary path even when proof is lost.
pub(in crate::server) fn observe_collect(
    fixture: &mut GameFixture<OrdinaryContext, HOST_RETRY_CAPACITY>,
    leg: Leg,
    value: CallbackValue<'_>,
    actual_tick: u64,
    stamp: Option<Stamp>,
    raw_source: Option<CollectedInput>,
) -> CallbackRecord {
    let ordinary = value.ordinary();
    let checked = fixture.record_collect(actual_tick, &ordinary.input, stamp, value.released());
    let source = raw_source.filter(|source| {
        source.collect_ordinal > 0
            && source.peer == ordinary.peer
            && source.epoch == ordinary.input.epoch
            && source.input_sequence == ordinary.input.sequence
            && source.target_tick == ordinary.input.target_tick
            && source.action == ordinary.input.action
            && source.collected_tick == actual_tick
    });
    let release = source.and_then(|source| {
        let row = checked.release.ok()?;
        let item = value.released()?;
        project_release(leg, actual_tick, row, item, source)
    });
    if release.is_none() {
        fixture.observation_unavailable();
    }
    CallbackRecord {
        leg: match leg {
            Leg::Zero => TrialLeg::Zero,
            Leg::Impaired => TrialLeg::Impaired,
        },
        current: checked.checked_current,
        prior: match checked.prior {
            CallbackOrder::NoneObserved => TrialPriorCallback::NoneObserved,
            CallbackOrder::Observed(order) => TrialPriorCallback::Observed(order),
            CallbackOrder::Unavailable => TrialPriorCallback::Unavailable,
        },
        provenance: release.map_or(
            TrialCallbackProvenance::Unavailable,
            TrialCallbackProvenance::Release,
        ),
        observed: TrialCollectedInput {
            peer: ordinary.peer,
            epoch: ordinary.input.epoch,
            input_sequence: ordinary.input.sequence,
            target_tick: ordinary.input.target_tick,
            collected_tick: actual_tick,
            source,
        },
    }
}

fn project_release(
    leg: Leg,
    actual_tick: u64,
    row: ObservedRow,
    item: &Released<LocalAction<OrdinaryContext>>,
    source: CollectedInput,
) -> Option<TrialRelease> {
    let coordinate = item.coordinate?;
    if coordinate.origin.event != item.event
        || coordinate.ordinal != item.ordinal
        || coordinate.copy != item.copy
        || coordinate.planned_tick != item.planned_tick
        || row.leg != leg
        || row.stamp.tick != actual_tick
        || row.intent != *item.value.carrier.intent()
        || !matches!(row.fact, Fact::Occurrence { coordinate: observed, phase: Phase::Collected } if observed == coordinate)
    {
        return None;
    }
    Some(TrialRelease {
        source: TrialSource {
            input: TrialInput {
                action: row.intent.action,
                event: match item.event {
                    EventId::E0 => TrialEvent::E0,
                    EventId::E1 => TrialEvent::E1,
                    EventId::E2 => TrialEvent::E2,
                    EventId::E3 => TrialEvent::E3,
                    EventId::E4 => TrialEvent::E4,
                },
                pair: TrialSourcePair {
                    formation: row.pair.formation.as_nonzero(),
                    occurrence: row.pair.occurrence.as_nonzero(),
                },
                peer: source.peer,
                player: source.player,
                epoch: source.epoch,
                input_sequence: source.input_sequence,
                target_tick: source.target_tick,
            },
            original_arrival_ordinal: coordinate.origin.raw.0.get(),
            available_tick: item.available_tick,
            source_tick: item.source_tick,
        },
        release_ordinal: item.ordinal,
        copy: match item.copy {
            CopyKind::Original => TrialCopy::Original,
            CopyKind::Copy => TrialCopy::AuthoredCopy,
        },
        planned_release_tick: item.planned_tick,
        actual_release_tick: item.actual_release_tick,
    })
}

#[cfg(test)]
#[path = "trial_observer_tests.rs"]
mod tests;
