//! Composition for the opt-in, fixed five-action developer gameplay trial.
#![cfg(all(debug_assertions, feature = "gameplay-trial"))]

use std::num::NonZeroU64;

use super::carrier::TrialCarrier;
use super::local_fixture::{CallbackOrder, Fixture, Released, Source, SourceResult};
use super::occurrence::AppendKind;
use super::timeline::{CopyKind, EventId, Leg};
use super::trial_ledger::{Fact, Gap, ObservedRow, Phase, Stamp, TrialLedger};
use super::{Action, InputIntent};

/// Five originals can cause at most ten ordinary retry calls in the fixed fixture.
pub(crate) const HOST_RETRY_CAPACITY: usize = 10;

/// The caller carries the actual, unchanged ordinary context alongside the value.
pub(crate) struct LocalAction<C> {
    pub(crate) carrier: TrialCarrier,
    pub(crate) context: C,
}

pub(crate) struct CollectObservation {
    pub(crate) prior: CallbackOrder,
    pub(crate) checked_current: Option<NonZeroU64>,
    pub(crate) release: Result<ObservedRow, Gap>,
}

pub(crate) struct GameFixture<C, const RETRIES: usize> {
    anchor: u64,
    fixture: Fixture<LocalAction<C>, RETRIES>,
}

impl<C, const RETRIES: usize> GameFixture<C, RETRIES> {
    pub(crate) fn new(leg: Leg, anchor: u64) -> Result<Self, Gap> {
        Ok(Self {
            anchor,
            fixture: Fixture::new(leg, anchor)?,
        })
    }

    /// Use for genuine raw arrivals, retries and actual later dispositions.
    /// Failure leaves the carrier untouched and only reduces evidence.
    pub(crate) fn observe(
        &mut self,
        stamp: Stamp,
        action: &LocalAction<C>,
        fact: Fact,
    ) -> Result<ObservedRow, Gap> {
        self.fixture
            .evidence()
            .observe(stamp, &action.carrier, fact)
    }

    pub(crate) fn ordinary(&mut self, action: LocalAction<C>, unavailable: bool) -> LocalAction<C> {
        self.fixture.ordinary(action, unavailable)
    }

    /// The caller already knows this is one of the five locally authored originals.
    /// An observed retry or different ordinary action always takes the immediate
    /// path. An evidence failure cannot suppress a genuine action.
    pub(crate) fn at_source(
        &mut self,
        tick: u64,
        event: EventId,
        source: Source<LocalAction<C>>,
        observe_source: impl FnOnce(
            &mut TrialLedger<RETRIES>,
            &Source<LocalAction<C>>,
            super::timeline::Disposition,
            u64,
        ),
    ) -> SourceResult<LocalAction<C>> {
        let carrier = &source.value.carrier;
        let intent = carrier.intent();
        if intent.action != Action::Move(1)
            || intent.target_tick != self.anchor + u64::from(event.target_offset())
            || carrier
                .provenance()
                .is_some_and(|p| p.kind != AppendKind::Original || p.event != event.source_offset())
        {
            return SourceResult::Immediate(self.fixture.ordinary(source.value, true));
        }
        self.fixture.at_source(tick, event, source, observe_source)
    }

    /// This copies only the existing local carrier and ordinary context. It
    /// creates no new formation or occurrence root, and does not perform an
    /// append. The caller dispatches the value synchronously at the boundary.
    pub(crate) fn release_due(
        &mut self,
        actual_tick: u64,
        mut copy_context: impl FnMut(&C) -> C,
        dispatch: impl FnMut(&mut TrialLedger<RETRIES>, Released<LocalAction<C>>),
    ) {
        self.fixture.release_due(
            actual_tick,
            |value| LocalAction {
                carrier: value.carrier.owned_for_append(),
                context: copy_context(&value.context),
            },
            dispatch,
        );
    }

    /// At the single genuine callback. A successful release join still needs
    /// the ordinary native callback row from the same writer invocation.
    pub(crate) fn record_collect(
        &mut self,
        actual_tick: u64,
        actual_intent: &InputIntent,
        stamp: Option<Stamp>,
        released: Option<&Released<LocalAction<C>>>,
    ) -> CollectObservation {
        let current = stamp.filter(|s| s.tick == actual_tick).map(|s| s.order);
        let (prior, checked_current) = self.fixture.record_collect(current);
        let release = match (
            checked_current,
            released
                .filter(|item| item.value.carrier.intent() == actual_intent)
                .and_then(|r| r.coordinate.map(|coordinate| (coordinate, r))),
        ) {
            (Some(order), Some((coordinate, item))) => self.fixture.evidence().observe(
                Stamp {
                    order,
                    tick: actual_tick,
                },
                &item.value.carrier,
                Fact::Occurrence {
                    coordinate,
                    phase: Phase::Collected,
                },
            ),
            _ => {
                self.fixture.observation_unavailable();
                Err(Gap::ObserverLoss)
            }
        };
        CollectObservation {
            prior,
            checked_current,
            release,
        }
    }

    pub(crate) fn observation_unavailable(&mut self) {
        self.fixture.observation_unavailable();
    }

    pub(crate) fn completion(&self, independently_observed_tick: u64) -> Result<(), Gap> {
        self.fixture.completion(independently_observed_tick)
    }

    pub(crate) fn finish(
        self,
        independently_observed_tick: u64,
        cancel: impl FnMut(Source<LocalAction<C>>, u64, CopyKind),
    ) -> Result<(), Gap> {
        self.fixture.finish(independently_observed_tick, cancel)
    }
}

#[cfg(test)]
#[path = "gameplay_fixture_cases.rs"]
mod cases;
