//! Fixed developer-only local fixture. The owner selects the leg and owns
//! opaque already-authored items, including their unchanged ordinary context.
#![cfg(all(debug_assertions, feature = "gameplay-trial"))]

use std::num::NonZeroU64;

use super::timeline::{CopyKind, Disposition, EventId, Leg, timeline};
use super::trial_ledger::{Coordinate, FINAL_OFFSET, Gap, Origin, TrialLedger};

pub(crate) struct Source<T> {
    pub(crate) value: T,
    pub(crate) available_tick: u64,
    pub(crate) origin: Option<Origin>,
}

struct Held<T> {
    source: Source<T>,
    source_tick: u64,
    kind: CopyKind,
}

pub(crate) enum SourceResult<T> {
    Retained,
    Dropped(T),
    Immediate(T),
}

pub(crate) struct Released<T> {
    pub(crate) value: T,
    pub(crate) event: EventId,
    pub(crate) ordinal: u8,
    pub(crate) copy: CopyKind,
    pub(crate) available_tick: u64,
    pub(crate) source_tick: u64,
    pub(crate) planned_tick: u64,
    pub(crate) actual_release_tick: u64,
    pub(crate) coordinate: Option<Coordinate>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum CallbackOrder {
    NoneObserved,
    Observed(NonZeroU64),
    Unavailable,
}

pub(crate) struct Fixture<T, const RETRIES: usize> {
    ledger: TrialLedger<RETRIES>,
    leg: Leg,
    anchor: u64,
    held: [Option<Held<T>>; 5],
    source_mask: u8,
    release_mask: u8,
    prior_collect: CallbackOrder,
    last_known_collect: Option<NonZeroU64>,
    last_dispatch_tick: Option<u64>,
}

impl<T, const RETRIES: usize> Fixture<T, RETRIES> {
    pub(crate) fn new(leg: Leg, anchor: u64) -> Result<Self, Gap> {
        Ok(Self {
            ledger: TrialLedger::new(leg, anchor)?,
            leg,
            anchor,
            held: std::array::from_fn(|_| None),
            source_mask: 0,
            release_mask: 0,
            prior_collect: CallbackOrder::NoneObserved,
            last_known_collect: None,
            last_dispatch_tick: None,
        })
    }

    /// Immediate ordinary handoff. Observation failure does not consume the value.
    pub(crate) fn ordinary(&mut self, value: T, observation_unavailable: bool) -> T {
        if observation_unavailable {
            self.observation_unavailable();
        }
        value
    }

    pub(crate) fn evidence(&mut self) -> &mut TrialLedger<RETRIES> {
        &mut self.ledger
    }

    pub(crate) fn observation_unavailable(&mut self) {
        self.ledger.observation_lost();
    }

    /// Call on the real authored slot, before any same-tick release. The caller
    /// supplies only a genuine local original. Ordinary retries take ordinary().
    pub(crate) fn at_source(
        &mut self,
        tick: u64,
        event: EventId,
        mut source: Source<T>,
        observe_source: impl FnOnce(&mut TrialLedger<RETRIES>, &Source<T>, Disposition, u64),
    ) -> SourceResult<T> {
        let index = usize::from(event.source_offset());
        let bit = 1 << index;
        let Some(decision) = self.ledger.plan_at(tick).and_then(|slot| slot.source) else {
            self.observation_unavailable();
            return SourceResult::Immediate(source.value);
        };
        if decision.event != event
            || self.source_mask & bit != 0
            || source.available_tick > tick
            || self.last_dispatch_tick.is_some_and(|prior| prior >= tick)
        {
            self.observation_unavailable();
            return SourceResult::Immediate(source.value);
        }
        self.source_mask |= bit;
        if source.origin.is_none_or(|origin| origin.event != event) {
            source.origin = None;
            self.observation_unavailable();
        }

        observe_source(&mut self.ledger, &source, decision.disposition, tick);
        match decision.disposition {
            Disposition::Drop => SourceResult::Dropped(source.value),
            Disposition::Retain => {
                self.held[index] = Some(Held {
                    source,
                    source_tick: tick,
                    kind: CopyKind::Original,
                });
                SourceResult::Retained
            }
        }
    }

    /// At the real local dispatch boundary for tick, in authored ordinal order.
    /// make_copy is the actual local owned-copy operation on value AND context.
    /// It is used only to park a copy for a later distinct authored dispatch.
    /// dispatch performs the ordinary handoff here, even if coordinate is absent.
    pub(crate) fn release_due(
        &mut self,
        tick: u64,
        mut make_copy: impl FnMut(&T) -> T,
        mut dispatch: impl FnMut(&mut TrialLedger<RETRIES>, Released<T>),
    ) {
        if self.last_dispatch_tick.is_some_and(|prior| prior >= tick) {
            self.observation_unavailable();
            return;
        }
        self.last_dispatch_tick = Some(tick);
        let Some(slot) = self.ledger.plan_at(tick) else {
            return;
        };
        for release in slot.releases {
            let bit = 1 << release.ordinal;
            if self.release_mask & bit != 0 {
                continue;
            }
            let index = usize::from(release.event.source_offset());
            let Some(held) = self.held[index].take() else {
                self.observation_unavailable();
                continue;
            };
            if held.kind != release.kind {
                self.held[index] = Some(held);
                self.observation_unavailable();
                continue;
            }
            self.release_mask |= bit;
            let planned_tick = self.anchor + u64::from(slot.offset);
            if release.kind == CopyKind::Original
                && timeline(self.leg).iter().any(|later| {
                    later
                        .releases
                        .iter()
                        .any(|entry| entry.event == release.event && entry.kind == CopyKind::Copy)
                })
            {
                self.held[index] = Some(Held {
                    source: Source {
                        value: make_copy(&held.source.value),
                        available_tick: held.source.available_tick,
                        origin: held.source.origin,
                    },
                    source_tick: held.source_tick,
                    kind: CopyKind::Copy,
                });
            }
            let coordinate = held.source.origin.map(|origin| Coordinate {
                origin,
                ordinal: release.ordinal,
                copy: release.kind,
                planned_tick,
            });
            dispatch(
                &mut self.ledger,
                Released {
                    value: held.source.value,
                    event: release.event,
                    ordinal: release.ordinal,
                    copy: release.kind,
                    available_tick: held.source.available_tick,
                    source_tick: held.source_tick,
                    planned_tick,
                    actual_release_tick: tick,
                    coordinate,
                },
            );
        }
    }

    /// Invoke exactly once per actual Collect, including unavailable provenance.
    /// This application order is independent of the ledger's last observation
    /// and never stands for the current native callbackRef.
    pub(crate) fn record_collect(
        &mut self,
        current: Option<NonZeroU64>,
    ) -> (CallbackOrder, Option<NonZeroU64>) {
        let prior = self.prior_collect;
        if let Some(now) = current {
            if self
                .last_known_collect
                .is_none_or(|previous| now > previous)
            {
                self.last_known_collect = Some(now);
                self.prior_collect = CallbackOrder::Observed(now);
                return (prior, Some(now));
            }
            self.prior_collect = CallbackOrder::Unavailable;
            self.observation_unavailable();
            return (prior, None);
        }
        self.prior_collect = CallbackOrder::Unavailable;
        self.observation_unavailable();
        (prior, None)
    }

    fn has_complete_schedule(&self, observed_through: u64) -> bool {
        let expected_release_mask = match self.leg {
            Leg::Zero => 0b01_1111,
            Leg::Impaired => 0b11_1111,
        };
        observed_through == self.anchor + FINAL_OFFSET
            && self.source_mask == 0b01_1111
            && self.release_mask == expected_release_mask
    }

    /// The selected capture can close without interrupting ordinary input handling.
    pub(crate) fn completion(&self, observed_through: u64) -> Result<(), Gap> {
        self.ledger.completion(observed_through)?;
        if !self.has_complete_schedule(observed_through) || self.held.iter().any(Option::is_some) {
            return Err(Gap::Incomplete);
        }
        Ok(())
    }

    /// Local ledger completeness only. Return held values during explicit
    /// teardown through the ordinary owner's cancellation handler.
    pub(crate) fn finish(
        mut self,
        observed_through: u64,
        mut cancel_held: impl FnMut(Source<T>, u64, CopyKind),
    ) -> Result<(), Gap> {
        if !self.has_complete_schedule(observed_through) {
            self.observation_unavailable();
        }
        for held in self.held.into_iter().flatten() {
            self.ledger.lifecycle_ended();
            cancel_held(held.source, held.source_tick, held.kind);
        }
        self.ledger.finish(observed_through)
    }
}

#[cfg(test)]
mod tests {
    use super::super::trial_ledger::RawRef;
    use super::*;
    use EventId::{E0, E1, E2, E3, E4};

    const T: u64 = 1000;

    fn source(event: EventId, observed: bool) -> Source<(EventId, u16)> {
        Source {
            value: (event, 160),
            available_tick: T + u64::from(event.source_offset()) - 1,
            origin: observed.then(|| Origin {
                event,
                raw: RawRef(NonZeroU64::new(u64::from(event.source_offset()) + 1).unwrap()),
            }),
        }
    }

    include!("cases/local_fixture/two_frozen_release_lists_preserve_the_owned_context.rs");

    include!("cases/local_fixture/unavailable_observation_still_dispatches_once.rs");

    include!("cases/local_fixture/missed_original_cannot_be_relabelled_as_copy.rs");

    include!("cases/local_fixture/collect_order_has_a_separate_history_and_preserves_a_gap.rs");
}
