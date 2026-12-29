//! One application owner for the selected leg. Inputs are moved, never matched back by key.
use super::{
    AuthorityFact, CollectedInput, TrialLeg,
    observations::{Observation, Sink, TrialEndResult},
    trial_application::{GameplayCall, HostLedger, MotionArrival, PendingSource, SelectedHost},
};
use crate::{
    server::authority::trial_observer::{OrdinaryContext, observe_setup_collect},
    shared::{
        networking::InputIntent,
        trial::{
            AppendKind, GameplayInput,
            timeline::EventId,
            trial_ledger::{Origin, Outcome, Stamp},
        },
    },
};
use bevy::prelude::*;
use std::{cell::Cell, collections::VecDeque, num::NonZeroU64};

#[derive(Message)]
pub(crate) struct Decoded {
    value: GameplayInput,
    context: OrdinaryContext,
}

impl From<(Entity, GameplayInput, bool)> for Decoded {
    fn from((peer, value, reliable): (Entity, GameplayInput, bool)) -> Self {
        Self {
            value,
            context: OrdinaryContext { peer, reliable },
        }
    }
}

impl Decoded {
    pub(in crate::server) fn ordinary(&self) -> (Entity, &InputIntent, bool) {
        let input = match &self.value {
            GameplayInput::Setup(input) => input,
            GameplayInput::Motion(_, value) => value.intent(),
        };
        (self.context.peer, input, self.context.reliable)
    }
}

/// Selected replacement for the original Collect system's input parameter.
/// Use its existing fact writer. No additional Collect system or reader.
#[derive(bevy::ecs::system::SystemParam)]
pub(in crate::server) struct GameplayIntake<'w> {
    decoded: ResMut<'w, Messages<Decoded>>,
    game: Option<ResMut<'w, SelectedGame>>,
}

impl GameplayIntake<'_> {
    /// Call once per Collect, even when no new items arrived. The ordinary owner
    /// supplies only its ordinary player observation. No game exists before binding.
    pub(in crate::server) fn begin(
        &mut self,
        tick: &crate::server::simulation::Tick,
        last_collected: u64,
        facts: &mut MessageWriter<AuthorityFact>,
        observed: impl FnMut(&Decoded) -> Option<u64>,
    ) -> Option<&mut SelectedGame> {
        let game = self.game.as_deref_mut()?;
        game.apply(
            &mut self.decoded,
            tick.current(),
            last_collected,
            observed,
            |fact| {
                facts.write(fact);
            },
        );
        Some(game)
    }
}

#[derive(Resource)]
pub(crate) struct SelectedGame {
    host: SelectedHost,
    segment: u64,
    leg: TrialLeg,
    terminal_observed: bool,
    pending: [Option<PendingSource>; 5],
    ready: VecDeque<GameplayCall>,
    raw: u64,
    order: u64,
}

pub(super) fn record_terminal(
    tick: Res<crate::server::simulation::Tick>,
    trace: Res<crate::server::simulation::Trace>,
    selected: Option<ResMut<SelectedGame>>,
    sink: Option<ResMut<Sink>>,
) {
    if let (Some(mut selected), Some(mut sink)) = (selected, sink)
        && let Some(row) = selected.terminal(
            tick.committed(),
            false,
            trace
                .records()
                .back()
                .is_some_and(|record| record.tick == tick.committed()),
        )
    {
        sink.record(row);
    }
}

pub(super) fn terminal_at_exit(world: &mut World, tick: u64) -> Option<Observation> {
    let mut selected = world.get_resource_mut::<SelectedGame>()?;
    // The final fixed observation should already be present. Never infer it from exit.
    selected.terminal(tick, true, false)
}

fn next(number: &mut u64) -> Option<NonZeroU64> {
    *number = number.checked_add(1)?;
    NonZeroU64::new(*number)
}

impl SelectedGame {
    pub(crate) fn new(
        leg: crate::shared::trial::timeline::Leg,
        segment: u64,
    ) -> Result<Self, &'static str> {
        let host =
            SelectedHost::new(leg, segment).map_err(|_| "invalid selected gameplay segment")?;
        Ok(Self {
            host,
            segment,
            leg: match leg {
                crate::shared::trial::timeline::Leg::Zero => TrialLeg::Zero,
                crate::shared::trial::timeline::Leg::Impaired => TrialLeg::Impaired,
            },
            terminal_observed: false,
            pending: std::array::from_fn(|_| None),
            ready: VecDeque::new(),
            raw: 0,
            order: 0,
        })
    }

    /// Once per actual Collect, before iterating ready values. The caller supplies
    /// only the ordinary player. The application label carries the actual append kind.
    fn apply(
        &mut self,
        decoded: &mut Messages<Decoded>,
        tick: u64,
        last_collected: u64,
        mut observed: impl FnMut(&Decoded) -> Option<u64>,
        mut emit: impl FnMut(AuthorityFact),
    ) {
        let Self {
            host,
            segment,
            pending,
            ready,
            raw,
            order,
            ..
        } = self;
        // Queue and source callbacks interleave synchronously on one local clock.
        let seq = Cell::new(*order);
        let stamp = || {
            let value = seq.get().checked_add(1)?;
            seq.set(value);
            Some(Stamp {
                order: NonZeroU64::new(value)?,
                tick,
            })
        };
        let mut invoke = |call: GameplayCall,
                          ledger: Option<&mut HostLedger>,
                          emit: &mut dyn FnMut(AuthorityFact)| {
            ready.push_back(call);
            if let (Some(ledger), Some(queued)) = (ledger, ready.back()) {
                if let Some(at) = stamp() {
                    queued.queued_during_dispatch(ledger, at, last_collected, emit);
                } else {
                    ledger.observation_lost();
                }
            }
        };
        for item in decoded.drain() {
            // Target offsets select only a fixture slot, never an occurrence or player.
            let player = item.value.route().and_then(|_| observed(&item));
            let authored = match &item.value {
                GameplayInput::Motion(AppendKind::Original, carrier)
                    if carrier.intent().action == crate::shared::networking::Action::Move(1) =>
                {
                    use EventId::*;
                    [E0, E1, E2, E3, E4].into_iter().find(|event| {
                        carrier.intent().target_tick == *segment + u64::from(event.target_offset())
                    })
                }
                _ => None,
            };
            let handle = host.accept(
                item.value,
                item.context,
                || MotionArrival {
                    ordinal: next(raw),
                    tick,
                    player,
                    stamp: stamp(),
                    authored,
                },
                &mut emit,
                &mut invoke,
            );
            if let Some(value) = handle {
                if let Some(event) = authored {
                    let index = usize::from(event.source_offset());
                    if tick <= *segment + index as u64 && pending[index].is_none() {
                        pending[index] = Some(value);
                        continue;
                    }
                }
                host.forward_without_slot(value, &mut emit, &mut invoke);
            }
        }
        for (index, slot) in pending.iter_mut().enumerate() {
            let due = *segment + index as u64;
            if tick >= due
                && let Some(value) = slot.take()
            {
                if tick == due {
                    // Only the fixture consumes a deliberate drop.
                    let _ = host.source_slot(value, tick, stamp, &mut emit, &mut invoke);
                } else {
                    host.forward_without_slot(value, &mut emit, &mut invoke);
                }
            }
        }
        host.release_due(tick, stamp, &mut emit, &mut invoke);
        *order = seq.get();
    }

    fn terminal(
        &mut self,
        tick: u64,
        exiting: bool,
        committed_record: bool,
    ) -> Option<Observation> {
        use crate::shared::trial::trial_ledger::{FINAL_OFFSET, Gap};

        let final_tick = self.segment + FINAL_OFFSET;
        if self.terminal_observed || (!exiting && tick < final_tick) {
            return None;
        }
        self.terminal_observed = true;
        let result = if tick < final_tick
            || !self.ready.is_empty()
            || self.pending.iter().any(Option::is_some)
        {
            TrialEndResult::Unfinished
        } else if exiting || !committed_record || tick != final_tick {
            TrialEndResult::Lost
        } else {
            match self.host.completion(tick) {
                Ok(()) => TrialEndResult::Finished,
                Err(Gap::Incomplete | Gap::LifecycleEnded) => TrialEndResult::Unfinished,
                Err(Gap::ObserverLoss | Gap::MissingPair) => TrialEndResult::Lost,
                Err(_) => TrialEndResult::Refused,
            }
        };
        Some(Observation::GameplayTrialEnd {
            leg: self.leg,
            tick,
            final_tick,
            result,
        })
    }

    /// Consume only after the actual last fixed tick and after the ordinary owner
    /// has handled outstanding calls. Never manufacture a successful drain.
    pub(in crate::server) fn finish(
        self,
        observed_tick: u64,
        cancel: impl FnMut(
            crate::shared::trial::local_fixture::Source<
                crate::shared::trial::gameplay_fixture::LocalAction<OrdinaryContext>,
            >,
            u64,
            crate::shared::trial::timeline::CopyKind,
        ),
    ) -> Result<(), crate::shared::trial::trial_ledger::Gap> {
        let unfinished = !self.ready.is_empty() || self.pending.iter().any(Option::is_some);
        self.host.finish(observed_tick, cancel)?;
        if unfinished {
            return Err(crate::shared::trial::trial_ledger::Gap::Incomplete);
        }
        Ok(())
    }

    pub(in crate::server) fn pop(&mut self) -> Option<GameplayCall> {
        self.ready.pop_front()
    }

    /// Replace one standalone observation at the existing successful Collect site.
    pub(in crate::server) fn collected(
        &mut self,
        call: &GameplayCall,
        tick: u64,
        source: Option<CollectedInput>,
    ) -> AuthorityFact {
        let stamp = if call.is_setup() {
            None
        } else {
            next(&mut self.order).map(|order| Stamp { order, tick })
        };
        self.host
            .collect(call, tick, stamp, source)
            .unwrap_or_else(|| observe_setup_collect(&call.ordinary(), tick, source))
    }

    /// Same-call terminal observer. Stamp comes from this existing app clock;
    /// unavailable order or retry provenance is passed through, never invented.
    pub(in crate::server) fn observe_settled(
        &mut self,
        origin: super::trial_application::SettlementOrigin,
        tick: u64,
        outcome: super::trial_application::SettledOutcome,
        actual_retry_origin: Option<Origin>,
        mut emit: impl FnMut(AuthorityFact),
    ) {
        let stamp = next(&mut self.order).map(|order| Stamp { order, tick });
        self.host
            .observe_settled(origin, stamp, outcome, actual_retry_origin, &mut emit);
    }

    pub(in crate::server) fn disposition(
        &mut self,
        call: &GameplayCall,
        tick: u64,
        outcome: Outcome,
        retry_origin: Option<Origin>,
        mut emit: impl FnMut(AuthorityFact),
    ) {
        if !call.is_setup()
            && let Some(order) = next(&mut self.order)
        {
            self.host.disposition(
                call,
                Stamp { order, tick },
                outcome,
                retry_origin,
                &mut emit,
            );
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shared::{
        networking::Action,
        trial::{TrialCarrier, TrialLedger, timeline::Leg},
    };

    const T: u64 = 1000;
    fn selected(leg: Leg) -> SelectedGame {
        SelectedGame::new(leg, T).unwrap()
    }

    fn input(index: u8) -> InputIntent {
        InputIntent {
            epoch: 2,
            sequence: u64::from(index) + 2,
            target_tick: T + 12 + u64::from(index),
            action: Action::Move(1),
        }
    }

    #[test]
    fn terminal_requires_the_committed_final_record_and_is_single_shot() {
        let mut game = selected(Leg::Zero);
        assert!(game.terminal(T + 56, false, true).is_none());
        assert!(matches!(
            game.terminal(T + 57, false, true),
            Some(Observation::GameplayTrialEnd {
                result: TrialEndResult::Unfinished,
                ..
            })
        ));
        assert!(game.terminal(T + 57, false, true).is_none());
        assert!(game.terminal(T + 58, true, false).is_none());

        let mut early = selected(Leg::Impaired);
        assert!(matches!(
            early.terminal(T + 56, true, false),
            Some(Observation::GameplayTrialEnd {
                result: TrialEndResult::Unfinished,
                ..
            })
        ));
        let mut missing = selected(Leg::Impaired);
        assert!(matches!(
            missing.terminal(T + 57, false, false),
            Some(Observation::GameplayTrialEnd {
                result: TrialEndResult::Lost,
                ..
            })
        ));
    }

    fn decoded(value: GameplayInput, reliable: bool) -> Decoded {
        (Entity::from_bits(1), value, reliable).into()
    }

    #[test]
    fn setup_has_one_native_callback_and_no_motion_stamp() {
        let mut selected = selected(Leg::Zero);
        let mut inputs = Messages::default();
        let take = InputIntent {
            action: Action::Take,
            sequence: 1,
            ..input(0)
        };
        inputs.write(decoded(GameplayInput::Setup(take), true));
        selected.apply(&mut inputs, T - 1, T - 2, |_| panic!(), |_| panic!());
        let call = selected.pop().unwrap();
        assert_eq!(call.ordinary().input, take);
        assert!(call.ordinary().reliable);
        assert!(matches!(
            selected.collected(&call, T - 1, None),
            AuthorityFact::HostInputCollected { .. }
        ));
        assert!(selected.pop().is_none());
        assert_eq!((selected.order, selected.raw), (0, 0));
    }

    #[test]
    fn zero_keeps_unavailable_motion_and_releases_once_at_source() {
        let mut selected = selected(Leg::Zero);
        let mut inputs = Messages::default();
        inputs.write(decoded(
            GameplayInput::Motion(
                AppendKind::Original,
                TrialCarrier::EvidenceUnavailable(input(0)),
            ),
            false,
        ));
        selected.apply(&mut inputs, T - 1, T - 2, |_| None, |_| {});
        assert!(selected.pop().is_none());
        selected.apply(&mut inputs, T, T - 1, |_| panic!(), |_| {});
        let call = selected.pop().unwrap();
        assert_eq!(call.ordinary().input, input(0));
        assert!(matches!(
            selected.collected(&call, T, None),
            AuthorityFact::GameplayTrialCollected(_)
        ));
        assert!(selected.pop().is_none());
        assert!(selected.finish(T + 57, |_, _, _| panic!()).is_err());
    }

    #[test]
    fn impaired_release_order_and_copies_use_one_queue() {
        let mut game = selected(Leg::Impaired);
        let mut inputs = Messages::default();
        let mut source = TrialLedger::new();
        let mut released = Vec::new();
        let events = [
            EventId::E0,
            EventId::E1,
            EventId::E2,
            EventId::E3,
            EventId::E4,
        ];
        for offset in 0..=57u64 {
            let tick = T + offset;
            let event = events.get(offset as usize).copied();
            if let Some(id) = event {
                let i = id.source_offset();
                let value = input(i);
                let root = source.form_result(i, value, tick - 4).unwrap();
                let actual = source.begin(value, Some(root), AppendKind::Original);
                inputs.write(decoded(
                    GameplayInput::Motion(AppendKind::Original, actual),
                    false,
                ));
            }
            game.apply(&mut inputs, tick, tick - 1, |_| Some(7), |_| {});
            while let Some(call) = game.pop() {
                released.push((offset, call.ordinary().input.sequence));
            }
        }
        assert_eq!(released, [(5, 3), (5, 5), (6, 3), (7, 2), (8, 2), (13, 6)]);
        assert_eq!(game.raw, 5);
        // No Collect or outcome observed, so this cannot prove closure.
        assert!(game.finish(T + 57, |_, _, _| panic!()).is_err());
    }

    #[test]
    fn identical_unwitnessed_retry_is_immediate_and_original_uses_slot() {
        let mut game = selected(Leg::Zero);
        let mut inputs = Messages::default();
        for kind in [AppendKind::Original, AppendKind::Retry] {
            inputs.write(decoded(
                GameplayInput::Motion(kind, TrialCarrier::EvidenceUnavailable(input(0))),
                false,
            ));
        }
        game.apply(&mut inputs, T - 1, T - 2, |_| None, |_| {});
        assert_eq!(game.pop().unwrap().ordinary().input, input(0));
        assert!(game.pop().is_none());
        game.apply(&mut inputs, T, T - 1, |_| panic!(), |_| {});
        assert_eq!(game.pop().unwrap().ordinary().input, input(0));
        assert!(game.pop().is_none());
        assert_eq!(game.raw, 2);
        assert!(game.finish(T + 57, |_, _, _| panic!()).is_err());
    }
}
