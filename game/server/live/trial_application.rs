//! Selected developer Host application bridge. All effects stay with its ordinary caller.
#![cfg(all(debug_assertions, feature = "gameplay-trial"))]

use std::num::NonZeroU64;

use crate::server::authority::trial_observer::{
    ApplicationInput, CallbackValue, OrdinaryContext, from_application,
};
use crate::shared::{
    networking::{InputIntent, ReceivedInput},
    trial::{
        AppendKind, GameplayInput,
        gameplay_fixture::{HOST_RETRY_CAPACITY, LocalAction},
        local_fixture::{Source, SourceResult},
        timeline::{CopyKind, EventId, Leg},
        trial_ledger::{Gap, Origin, Outcome, Stamp, TrialLedger},
    },
};

use super::{
    AuthorityFact, CollectedInput,
    trial_fixture::{HostTrial, RawAction, ReleasedAction},
};

pub(in crate::server) type HostLedger = TrialLedger<HOST_RETRY_CAPACITY>;
type OrdinaryAction = LocalAction<OrdinaryContext>;

pub(in crate::server) struct MotionArrival {
    pub ordinal: Option<NonZeroU64>,
    pub tick: u64,
    pub player: Option<u64>,
    pub stamp: Option<Stamp>,
    /// Independent local authored identity supplied by the selected app owner.
    pub authored: Option<EventId>,
}

pub(in crate::server) struct PendingSource {
    event: EventId,
    value: RawAction,
}

pub(in crate::server) enum SourceResultAtSlot {
    Retained,
    AuthoredDrop(OrdinaryAction),
    Forwarded,
}

enum Value {
    Setup(InputIntent, OrdinaryContext),
    Immediate(RawAction),
    Unscheduled(OrdinaryAction),
    Released(ReleasedAction),
}

/// The owning ordinary callback keeps this exact value through its result observation.
pub(in crate::server) struct GameplayCall(Value);

/// The original owning branch carries this value with its actual settlement.
pub(in crate::server) struct SettlementOrigin(Option<GameplayCall>);

impl std::fmt::Debug for SettlementOrigin {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("SettlementOrigin").finish_non_exhaustive()
    }
}
impl SettlementOrigin {
    pub(in crate::server) fn unavailable() -> Self {
        Self(None)
    }
}

/// An outcome supplied only by the branch that actually decided it.
#[derive(Clone, Copy)]
pub(in crate::server) enum SettledOutcome {
    Selected,
    Refused,
    Coalesced,
}

impl SettledOutcome {
    fn ledger_outcome(self) -> Outcome {
        match self {
            Self::Selected => Outcome::Selected,
            Self::Refused => Outcome::Refused,
            Self::Coalesced => Outcome::Coalesced,
        }
    }
}

impl GameplayCall {
    pub(in crate::server) fn into_settlement_origin(self) -> SettlementOrigin {
        SettlementOrigin(Some(self))
    }

    pub(in crate::server) fn is_setup(&self) -> bool {
        matches!(&self.0, Value::Setup(..))
    }
    pub(in crate::server) fn ordinary(&self) -> ReceivedInput {
        match &self.0 {
            Value::Setup(input, context) => received(*input, *context),
            Value::Immediate(raw) => received_action(raw.ordinary_value()),
            Value::Unscheduled(value) => received_action(value),
            Value::Released(value) => received_action(value.ordinary_value()),
        }
    }

    /// The synchronous branch may report its real queue observation before the next release.
    pub(in crate::server) fn queued_during_dispatch(
        &self,
        ledger: &mut HostLedger,
        stamp: Stamp,
        last_collected: u64,
        emit: &mut dyn FnMut(AuthorityFact),
    ) {
        if let Value::Released(value) = &self.0 {
            value.queued_during_dispatch(ledger, stamp, last_collected, emit);
        }
    }

    fn callback(&self) -> Option<CallbackValue<'_>> {
        match &self.0 {
            Value::Setup(..) => None,
            Value::Immediate(raw) => Some(CallbackValue::Immediate(raw.ordinary_value())),
            Value::Unscheduled(value) => Some(CallbackValue::Immediate(value)),
            Value::Released(value) => Some(HostTrial::released_callback(value)),
        }
    }
}

pub(in crate::server) struct SelectedHost {
    trial: HostTrial,
}

impl SelectedHost {
    pub(in crate::server) fn new(leg: Leg, segment_tick: u64) -> Result<Self, Gap> {
        Ok(Self {
            trial: HostTrial::new(leg, segment_tick)?,
        })
    }

    /// The caller uses the same ordinary invocation for setup, immediate and released values.
    /// A pending handle carries an independently identified original to its actual source slot.
    pub(in crate::server) fn accept(
        &mut self,
        input: GameplayInput,
        context: OrdinaryContext,
        arrival: impl FnOnce() -> MotionArrival,
        emit: &mut impl FnMut(AuthorityFact),
        invoke: &mut impl FnMut(GameplayCall, Option<&mut HostLedger>, &mut dyn FnMut(AuthorityFact)),
    ) -> Option<PendingSource> {
        let route = input.route();
        match from_application(input, context) {
            ApplicationInput::Setup(setup) => {
                invoke(GameplayCall(Value::Setup(setup.input, context)), None, emit);
                None
            }
            ApplicationInput::Motion(_kind, action) => {
                let arrival = arrival();
                let authored = arrival
                    .authored
                    .filter(|_| route == Some(AppendKind::Original));
                let value = self.trial.record_raw(
                    action,
                    arrival.ordinal,
                    arrival.tick,
                    arrival.player,
                    arrival.stamp,
                    emit,
                );
                if let Some(event) = authored {
                    Some(PendingSource { event, value })
                } else {
                    invoke(GameplayCall(Value::Immediate(value)), None, emit);
                    None
                }
            }
        }
    }

    /// Called once at the independent actual source slot, before same-tick releases.
    pub(in crate::server) fn source_slot(
        &mut self,
        pending: PendingSource,
        actual_tick: u64,
        stamp: impl FnMut() -> Option<Stamp>,
        emit: &mut impl FnMut(AuthorityFact),
        invoke: &mut impl FnMut(GameplayCall, Option<&mut HostLedger>, &mut dyn FnMut(AuthorityFact)),
    ) -> SourceResultAtSlot {
        match self
            .trial
            .at_source(pending.event, actual_tick, pending.value, stamp, emit)
        {
            SourceResult::Retained => SourceResultAtSlot::Retained,
            SourceResult::Dropped(value) => SourceResultAtSlot::AuthoredDrop(value),
            SourceResult::Immediate(value) => {
                invoke(GameplayCall(Value::Unscheduled(value)), None, emit);
                SourceResultAtSlot::Forwarded
            }
        }
    }

    /// The actual owner can forward the unchanged item if its local source slot is unavailable.
    pub(in crate::server) fn forward_without_slot(
        &mut self,
        pending: PendingSource,
        emit: &mut impl FnMut(AuthorityFact),
        invoke: &mut impl FnMut(GameplayCall, Option<&mut HostLedger>, &mut dyn FnMut(AuthorityFact)),
    ) {
        invoke(GameplayCall(Value::Immediate(pending.value)), None, emit);
    }

    pub(in crate::server) fn release_due(
        &mut self,
        actual_tick: u64,
        stamp: impl FnMut() -> Option<Stamp>,
        emit: &mut impl FnMut(AuthorityFact),
        invoke: &mut impl FnMut(GameplayCall, Option<&mut HostLedger>, &mut dyn FnMut(AuthorityFact)),
    ) {
        self.trial
            .release_due(actual_tick, stamp, emit, |ledger, value, emit| {
                invoke(GameplayCall(Value::Released(value)), Some(ledger), emit);
            });
    }

    /// At the actual Collect boundary, a Motion fact replaces that one native-only row.
    /// Setup keeps its original ordinary observer.
    pub(in crate::server) fn collect(
        &mut self,
        call: &GameplayCall,
        actual_tick: u64,
        stamp: Option<Stamp>,
        actual_source: Option<CollectedInput>,
    ) -> Option<AuthorityFact> {
        call.callback().map(|value| {
            self.trial
                .record_collect(value, actual_tick, stamp, actual_source)
        })
    }

    /// Use only for the true deferred queue event, instead of queued_during_dispatch.
    pub(in crate::server) fn queued(
        &mut self,
        call: &GameplayCall,
        stamp: Stamp,
        last_collected: u64,
        emit: &mut impl FnMut(AuthorityFact),
    ) {
        if let Value::Released(value) = &call.0 {
            self.trial.record_queue(value, stamp, last_collected, emit);
        }
    }

    /// A genuine disposition from the owning branch. Origin is the actual
    /// earlier original when the branch independently identifies a retry.
    pub(in crate::server) fn disposition(
        &mut self,
        call: &GameplayCall,
        stamp: Stamp,
        outcome: Outcome,
        retry_origin: Option<Origin>,
        emit: &mut impl FnMut(AuthorityFact),
    ) {
        match &call.0 {
            Value::Released(value) => self.trial.record_disposition(value, stamp, outcome, emit),
            Value::Immediate(raw) => {
                if let Some(origin) = retry_origin {
                    self.trial
                        .record_retry_disposition(raw, origin, stamp, outcome, emit);
                }
            }
            Value::Setup(..) | Value::Unscheduled(_) => {}
        }
    }

    /// Consume the retained original handle at the already-determined result.
    pub(in crate::server) fn observe_settled(
        &mut self,
        origin: SettlementOrigin,
        stamp: Option<Stamp>,
        outcome: SettledOutcome,
        actual_retry_origin: Option<Origin>,
        emit: &mut impl FnMut(AuthorityFact),
    ) {
        let Some(call) = origin.0 else {
            self.trial.observation_unavailable();
            return;
        };
        if call.is_setup() {
            return;
        }
        let Some(stamp) = stamp else {
            self.trial.observation_unavailable();
            return;
        };
        let has_origin = match &call.0 {
            Value::Released(_) => true,
            Value::Immediate(_) => actual_retry_origin.is_some(),
            Value::Setup(..) | Value::Unscheduled(_) => false,
        };
        if !has_origin {
            self.trial.observation_unavailable();
            return;
        }
        self.disposition(
            &call,
            stamp,
            outcome.ledger_outcome(),
            actual_retry_origin,
            emit,
        );
    }

    pub(super) fn completion(&self, observed_tick: u64) -> Result<(), Gap> {
        self.trial.completion(observed_tick)
    }

    pub(in crate::server) fn finish(
        self,
        observed_tick: u64,
        cancel: impl FnMut(Source<OrdinaryAction>, u64, CopyKind),
    ) -> Result<(), Gap> {
        self.trial.finish(observed_tick, cancel)
    }
}

fn received(input: InputIntent, context: OrdinaryContext) -> ReceivedInput {
    ReceivedInput {
        peer: context.peer,
        input,
        reliable: context.reliable,
    }
}

fn received_action(value: &OrdinaryAction) -> ReceivedInput {
    received(*value.carrier.intent(), value.context)
}

#[cfg(test)]
mod tests {
    use std::cell::Cell;

    use bevy::prelude::Entity;

    use crate::shared::{
        networking::Action,
        trial::{TrialCarrier, TrialLedger as SourceLedger},
    };

    use super::*;

    const T: u64 = 1000;

    #[test]
    fn equal_gameplay_keys_hold_distinct_settlement_sources() {
        let input = intent(Action::Move(1));
        let mut source = SourceLedger::new();
        let root = source.form_result(0, input, T).unwrap();
        let first = source.begin(input, Some(root), AppendKind::Original);
        let second = source.begin(input, Some(root), AppendKind::Retry);
        let first_pair = first.pair();
        let second_pair = second.pair();
        assert!(first_pair.is_some() && second_pair.is_some());
        assert_ne!(first_pair, second_pair);
        let a = GameplayCall(Value::Unscheduled(LocalAction {
            carrier: first,
            context: context(),
        }));
        let b = GameplayCall(Value::Unscheduled(LocalAction {
            carrier: second,
            context: context(),
        }));
        assert_eq!(a.ordinary().input, b.ordinary().input);
        let origin = b.into_settlement_origin();
        let Some(GameplayCall(Value::Unscheduled(retained))) = origin.0 else {
            panic!("actual moved call was not retained");
        };
        assert_eq!(retained.carrier.pair(), second_pair);
        assert_ne!(retained.carrier.pair(), first_pair);
    }

    #[test]
    fn already_determined_coalescing_is_preserved_as_coalescing() {
        assert_eq!(
            SettledOutcome::Coalesced.ledger_outcome(),
            Outcome::Coalesced
        );
        assert_eq!(SettledOutcome::Selected.ledger_outcome(), Outcome::Selected);
        assert_eq!(SettledOutcome::Refused.ledger_outcome(), Outcome::Refused);
    }

    #[test]
    fn missing_settlement_origin_emits_no_fabricated_disposition() {
        let mut host = SelectedHost::new(Leg::Zero, T).unwrap();
        host.observe_settled(
            SettlementOrigin::unavailable(),
            Some(Stamp {
                order: NonZeroU64::MIN,
                tick: T + 12,
            }),
            SettledOutcome::Coalesced,
            None,
            &mut |_| panic!("missing source must not emit a disposition"),
        );
    }

    fn intent(action: Action) -> InputIntent {
        InputIntent {
            epoch: 7,
            sequence: 3,
            target_tick: T + 12,
            action,
        }
    }

    fn context() -> OrdinaryContext {
        OrdinaryContext {
            peer: Entity::from_bits(1),
            reliable: true,
        }
    }

    fn arrival() -> MotionArrival {
        MotionArrival {
            ordinal: None,
            tick: T,
            player: None,
            stamp: None,
            authored: Some(EventId::E0),
        }
    }

    #[test]
    fn setup_invokes_the_ordinary_callback_once_without_trial_observation() {
        let mut app = SelectedHost::new(Leg::Zero, T).unwrap();
        let mut received = None;
        let setup = intent(Action::Take);
        assert!(
            app.accept(
                GameplayInput::Setup(setup),
                context(),
                || panic!("setup has no motion arrival"),
                &mut |_| panic!("setup has no trial fact"),
                &mut |call, ledger, _| {
                    assert!(ledger.is_none());
                    assert!(received.replace(call).is_none());
                },
            )
            .is_none()
        );
        let call = received.unwrap();
        assert_eq!(call.ordinary().input, setup);
        assert!(call.ordinary().reliable);
        assert!(app.collect(&call, T, None, None).is_none());
    }

    #[test]
    fn actual_retry_is_never_parked_as_an_authored_original() {
        let mut app = SelectedHost::new(Leg::Impaired, T).unwrap();
        let input = intent(Action::Move(1));
        let mut ledger = SourceLedger::new();
        let source = ledger.form_result(0, input, T).unwrap();
        let original = ledger.begin(input, Some(source), AppendKind::Original);
        let retry = ledger.begin(input, Some(source), AppendKind::Retry);
        assert_ne!(
            original.pair().unwrap().occurrence,
            retry.pair().unwrap().occurrence
        );
        let expected = retry.pair();
        let count = Cell::new(0);
        assert!(
            app.accept(
                GameplayInput::Motion(AppendKind::Retry, retry),
                context(),
                arrival,
                &mut |_| {},
                &mut |call, ledger, _| {
                    assert!(ledger.is_none());
                    let Value::Immediate(raw) = &call.0 else {
                        panic!("retry must use its ordinary route")
                    };
                    assert_eq!(raw.ordinary_value().carrier.pair(), expected);
                    assert_eq!(call.ordinary().input, input);
                    count.set(count.get() + 1);
                },
            )
            .is_none()
        );
        assert_eq!(count.get(), 1);
    }

    #[test]
    fn independently_authored_motion_keeps_the_route_with_no_observation() {
        let mut app = SelectedHost::new(Leg::Zero, T).unwrap();
        let input = intent(Action::Move(1));
        let mut call = None;
        let mut invoke =
            |next: GameplayCall, _: Option<&mut HostLedger>, _: &mut dyn FnMut(AuthorityFact)| {
                assert!(call.replace(next).is_none());
            };
        let pending = app
            .accept(
                GameplayInput::Motion(
                    AppendKind::Original,
                    TrialCarrier::EvidenceUnavailable(input),
                ),
                context(),
                arrival,
                &mut |_| {},
                &mut invoke,
            )
            .unwrap();
        assert!(matches!(
            app.source_slot(pending, T, || None, &mut |_| {}, &mut invoke),
            SourceResultAtSlot::Retained
        ));
        app.release_due(T, || None, &mut |_| {}, &mut invoke);
        let actual = call.unwrap();
        assert_eq!(actual.ordinary().input, input);
        assert!(matches!(
            app.collect(&actual, T, None, None),
            Some(AuthorityFact::GameplayTrialCollected(_))
        ));
        assert!(app.finish(T + 57, |_, _, _| {}).is_err());
    }
}
