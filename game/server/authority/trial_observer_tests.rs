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

include!("cases/trial_observer_tests/exact_released_value_projects_the_actual_collect.rs");
include!("cases/trial_observer_tests/missing_source_keeps_the_ordinary_value.rs");
include!("cases/trial_observer_tests/equal_payload_other_peer_cannot_supply_source.rs");
include!("cases/trial_observer_tests/immediate_value_never_acquires_a_release.rs");
include!("cases/trial_observer_tests/wrong_clock_sample_does_not_claim_current_order.rs");
include!("cases/trial_observer_tests/application_and_native_ordinals_stay_distinct.rs");
include!("cases/trial_observer_tests/wrong_action_or_tick_never_supplies_applied_lineage.rs");

fn expect_setup(value: ApplicationInput) -> ReceivedInput {
    let ApplicationInput::Setup(actual) = value else {
        panic!("setup was relabeled as trial movement")
    };
    actual
}

include!("cases/trial_observer_tests/setup_value_preserves_context_without_trial_lineage.rs");

include!("cases/trial_observer_tests/unavailable_motion_is_not_setup.rs");

include!("cases/trial_observer_tests/observed_motion_retains_real_append_pair.rs");

include!("cases/trial_observer_tests/setup_callback_emits_only_original_native_fact.rs");

include!("cases/trial_observer_tests/unavailable_motion_retains_the_actual_original_or_retry_kind.rs");

include!("cases/trial_observer_tests/trial_host_installs_its_own_schema.rs");
