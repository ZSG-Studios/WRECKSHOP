use super::*;
use crate::shared::{
    networking::{Action, InputIntent},
    trial::{
        AppendKind, TrialCarrier, TrialSource as FormationSource,
        local_fixture::{Source, SourceResult},
        timeline::Disposition,
        trial_ledger::{Arrival, ArrivalKind, Origin, RawRef},
    },
};

const T: u64 = 100;
fn stamp(order: u64, tick: u64) -> Stamp {
    Stamp {
        order: NonZeroU64::new(order).unwrap(),
        tick,
    }
}
fn intent() -> InputIntent {
    InputIntent {
        epoch: 41,
        sequence: 101,
        target_tick: T + 12,
        action: Action::Move(1),
    }
}
fn raw() -> CollectedInput {
    CollectedInput {
        collect_ordinal: 900,
        peer: Entity::PLACEHOLDER,
        player: 7,
        epoch: 41,
        input_sequence: 101,
        target_tick: T + 12,
        collected_tick: T,
        action: Action::Move(1),
    }
}
fn immediate() -> LocalAction<OrdinaryContext> {
    LocalAction {
        carrier: TrialCarrier::EvidenceUnavailable(intent()),
        context: OrdinaryContext {
            peer: Entity::PLACEHOLDER,
            reliable: false,
        },
    }
}
fn released() -> (
    GameFixture<OrdinaryContext, HOST_RETRY_CAPACITY>,
    Released<LocalAction<OrdinaryContext>>,
) {
    let mut fixture = GameFixture::new(Leg::Zero, T).unwrap();
    let mut formation = FormationSource::<15>::new();
    let root = formation.form_result(0, intent(), T - 4).unwrap();
    let value = LocalAction {
        carrier: formation.begin(intent(), Some(root), AppendKind::Original),
        context: OrdinaryContext {
            peer: Entity::PLACEHOLDER,
            reliable: false,
        },
    };
    let raw = RawRef(NonZeroU64::new(1).unwrap());
    let origin = Origin {
        event: EventId::E0,
        raw,
    };
    fixture
        .observe(
            stamp(1, T),
            &value,
            Fact::Raw(Arrival {
                event: EventId::E0,
                raw,
                kind: ArrivalKind::Original,
            }),
        )
        .unwrap();
    assert!(matches!(
        fixture.at_source(
            T,
            EventId::E0,
            Source {
                value,
                available_tick: T,
                origin: Some(origin)
            },
            |ledger, source, actual, tick| {
                assert_eq!(actual, Disposition::Retain);
                ledger
                    .observe(stamp(2, tick), &source.value.carrier, Fact::Source(origin))
                    .unwrap();
                ledger
                    .observe(
                        stamp(3, tick),
                        &source.value.carrier,
                        Fact::Decision { origin, actual },
                    )
                    .unwrap();
            }
        ),
        SourceResult::Retained
    ));
    let mut due = Vec::new();
    fixture.release_due(
        T,
        |context| *context,
        |ledger, item| {
            let coordinate = item.coordinate.unwrap();
            ledger
                .observe(
                    stamp(4, T),
                    &item.value.carrier,
                    Fact::Occurrence {
                        coordinate,
                        phase: Phase::Released,
                    },
                )
                .unwrap();
            ledger
                .observe(
                    stamp(5, T),
                    &item.value.carrier,
                    Fact::Occurrence {
                        coordinate,
                        phase: Phase::Queued {
                            last_collected: T - 1,
                        },
                    },
                )
                .unwrap();
            due.push(item);
        },
    );
    assert_eq!(due.len(), 1);
    (fixture, due.pop().unwrap())
}

#[test]
fn exact_released_value_projects_the_actual_collect() {
    let (mut fixture, item) = released();
    let value = CallbackValue::Released(&item);
    let ordinary = value.ordinary();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        value,
        T,
        Some(stamp(6, T)),
        Some(raw()),
    );
    assert_eq!(ordinary.input, intent());
    assert!(!ordinary.reliable);
    assert_eq!(record.observed.source, Some(raw()));
    let TrialCallbackProvenance::Release(release) = record.provenance else {
        panic!("missing genuine release")
    };
    assert_eq!(release.source.input.player, 7);
    assert_eq!(release.source.original_arrival_ordinal, 1);
    assert_eq!(release.actual_release_tick, T);
    assert!(matches!(
        record.into_fact(),
        AuthorityFact::GameplayTrialCollected(_)
    ));
}
#[test]
fn missing_source_keeps_the_ordinary_value() {
    let (mut fixture, item) = released();
    let before = CallbackValue::Released(&item).ordinary();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Released(&item),
        T,
        Some(stamp(6, T)),
        None,
    );
    assert!(matches!(
        record.provenance,
        TrialCallbackProvenance::Unavailable
    ));
    assert!(record.observed.source.is_none());
    let after = CallbackValue::Released(&item).ordinary();
    assert_eq!(before.input, after.input);
    assert_eq!(before.peer, after.peer);
    assert_eq!(before.reliable, after.reliable);
}
#[test]
fn equal_payload_other_peer_cannot_supply_source() {
    let (mut fixture, item) = released();
    let mut other = raw();
    let mut world = bevy::prelude::World::new();
    other.peer = world.spawn_empty().id();
    assert_ne!(other.peer, item.value.context.peer);
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Released(&item),
        T,
        Some(stamp(6, T)),
        Some(other),
    );
    assert!(record.observed.source.is_none());
    assert!(matches!(
        record.provenance,
        TrialCallbackProvenance::Unavailable
    ));
}
#[test]
fn immediate_value_never_acquires_a_release() {
    let mut fixture = GameFixture::new(Leg::Zero, T).unwrap();
    let value = immediate();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Immediate(&value),
        T,
        Some(stamp(1, T)),
        Some(raw()),
    );
    assert_eq!(record.observed.source, Some(raw()));
    assert!(matches!(
        record.provenance,
        TrialCallbackProvenance::Unavailable
    ));
    assert_eq!(*value.carrier.intent(), intent());
}
#[test]
fn wrong_clock_sample_does_not_claim_current_order() {
    let (mut fixture, item) = released();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Released(&item),
        T,
        Some(stamp(6, T + 1)),
        Some(raw()),
    );
    assert!(record.current.is_none());
    assert!(matches!(
        record.provenance,
        TrialCallbackProvenance::Unavailable
    ));
    assert_eq!(record.observed.collected_tick, T);
}
#[test]
fn application_and_native_ordinals_stay_distinct() {
    let (mut fixture, item) = released();
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Released(&item),
        T,
        Some(stamp(6, T)),
        Some(raw()),
    );
    assert_eq!(record.current.unwrap().get(), 6);
    assert_eq!(record.observed.source.unwrap().collect_ordinal, 900);
    assert!(matches!(record.prior, TrialPriorCallback::NoneObserved));
    // CallbackRecord has no callbackRef field or native sequence allocator.
    assert!(matches!(
        record.into_fact(),
        AuthorityFact::GameplayTrialCollected(_)
    ));
}
#[test]
fn wrong_action_or_tick_never_supplies_applied_lineage() {
    for change_tick in [false, true] {
        let (mut fixture, item) = released();
        let mut wrong = raw();
        if change_tick {
            wrong.collected_tick += 1;
        } else {
            wrong.action = Action::Move(-1);
        }
        let record = observe_collect(
            &mut fixture,
            Leg::Zero,
            CallbackValue::Released(&item),
            T,
            Some(stamp(6, T)),
            Some(wrong),
        );
        assert!(record.observed.source.is_none());
        assert!(matches!(
            record.provenance,
            TrialCallbackProvenance::Unavailable
        ));
        assert_eq!(*item.value.carrier.intent(), intent());
    }
}

#[test]
fn setup_value_preserves_context_without_trial_lineage() {
    let value = InputIntent {
        action: Action::Take,
        sequence: 1,
        ..intent()
    };
    let context = OrdinaryContext {
        peer: Entity::PLACEHOLDER,
        reliable: true,
    };
    let ApplicationInput::Setup(actual) = from_application(GameplayInput::Setup(value), context)
    else {
        panic!("setup was relabeled as trial movement")
    };
    assert_eq!(actual.peer, context.peer);
    assert_eq!(actual.reliable, context.reliable);
    assert_eq!(actual.input, value);
}

#[test]
fn unavailable_motion_is_not_setup() {
    let context = OrdinaryContext {
        peer: Entity::PLACEHOLDER,
        reliable: false,
    };
    let ApplicationInput::Motion(actual_kind, actual) = from_application(
        GameplayInput::Motion(
            AppendKind::Original,
            TrialCarrier::EvidenceUnavailable(intent()),
        ),
        context,
    ) else {
        panic!("missing evidence changed the actual variant")
    };
    assert_eq!(*actual.carrier.intent(), intent());
    assert!(actual.carrier.provenance().is_none());
    assert_eq!(actual_kind, AppendKind::Original);
    assert_eq!(actual.context.peer, context.peer);
    assert_eq!(actual.context.reliable, context.reliable);
}

#[test]
fn observed_motion_retains_real_append_pair() {
    let mut formation = FormationSource::<15>::new();
    let root = formation.form_result(0, intent(), T - 4).unwrap();
    for kind in [AppendKind::Original, AppendKind::Retry] {
        let carrier = formation.begin(intent(), Some(root), kind);
        let before = carrier.provenance().unwrap();
        let context = OrdinaryContext {
            peer: Entity::PLACEHOLDER,
            reliable: false,
        };
        let ApplicationInput::Motion(actual_kind, actual) =
            from_application(GameplayInput::Motion(kind, carrier), context)
        else {
            panic!("append was relabeled")
        };
        assert_eq!(actual.carrier.provenance(), Some(before));
        assert_eq!(actual_kind, kind);
        assert_eq!(*actual.carrier.intent(), intent());
    }
    // Value projection is not an append completion or delivery acknowledgement.
    assert!(
        formation
            .ledger()
            .attempts()
            .all(|a| a.completion.is_none())
    );
}

#[test]
fn setup_callback_emits_only_original_native_fact() {
    let value = ReceivedInput {
        peer: Entity::PLACEHOLDER,
        reliable: true,
        input: InputIntent {
            action: Action::Take,
            sequence: 1,
            ..intent()
        },
    };
    let source = CollectedInput {
        action: Action::Take,
        input_sequence: 1,
        ..raw()
    };
    let AuthorityFact::HostInputCollected {
        peer,
        epoch,
        input_sequence,
        target_tick,
        collected_tick,
        source: actual,
    } = observe_setup_collect(&value, T, Some(source))
    else {
        panic!("setup acquired a trial callback")
    };
    assert_eq!(peer, value.peer);
    assert_eq!(epoch, value.input.epoch);
    assert_eq!(input_sequence, 1);
    assert_eq!(target_tick, value.input.target_tick);
    assert_eq!(collected_tick, T);
    assert_eq!(actual, Some(source));
    assert!(matches!(
        observe_setup_collect(&value, T, None),
        AuthorityFact::HostInputCollected { source: None, .. }
    ));
}

#[test]
fn unavailable_motion_retains_the_actual_original_or_retry_kind() {
    for kind in [AppendKind::Original, AppendKind::Retry] {
        let context = OrdinaryContext {
            peer: Entity::PLACEHOLDER,
            reliable: false,
        };
        let ApplicationInput::Motion(actual_kind, value) = from_application(
            GameplayInput::Motion(kind, TrialCarrier::EvidenceUnavailable(intent())),
            context,
        ) else {
            panic!("missing lineage changed the actual application route")
        };
        assert_eq!(actual_kind, kind);
        assert_eq!(*value.carrier.intent(), intent());
        assert!(value.carrier.provenance().is_none());
        assert_eq!(value.context.peer, context.peer);
        assert_eq!(value.context.reliable, context.reliable);
    }
}
