#[test]
fn raw_arrival_serializes_the_actual_original_retry_and_wrong_direction() {
    for leg in [Leg::Zero, Leg::Impaired] {
        let mut host = HostTrial::new(leg, 1000).unwrap();
        let input = InputIntent {
            epoch: 2,
            sequence: 3,
            target_tick: 1012,
            action: Action::Move(1),
        };
        let mut ledger = TrialLedger::new();
        let root = ledger.form_result(0, input, 996).unwrap();
        for (index, (carrier, label, kind)) in [
            (
                ledger.begin(input, Some(root), AppendKind::Original),
                "right",
                "\"arrivalKind\":\"original\"",
            ),
            (
                ledger.begin(input, Some(root), AppendKind::Retry),
                "right",
                "\"arrivalKind\":\"retry\"",
            ),
            (
                TrialCarrier::EvidenceUnavailable(InputIntent {
                    action: Action::Move(-1),
                    ..input
                }),
                "left",
                "\"arrivalKind\":null",
            ),
        ]
        .into_iter()
        .enumerate()
        {
            let mut bytes = Vec::new();
            let ordinal = u64::try_from(index + 1).unwrap();
            let observed = *carrier.intent();
            let raw = host.record_raw(
                LocalAction {
                    carrier,
                    context: OrdinaryContext {
                        peer: Entity::from_bits(1),
                        reliable: false,
                    },
                },
                std::num::NonZeroU64::new(ordinal),
                1000,
                Some(7),
                None,
                &mut |fact| {
                    let AuthorityFact::GameplayTrial(fact) = fact else {
                        panic!("expected trial fact")
                    };
                    row(
                        &mut bytes,
                        Sequenced {
                            sequence: ordinal,
                            observation: Observation::GameplayTrial(fact),
                        },
                    )
                    .unwrap();
                },
            );
            assert_eq!(*raw.ordinary_value().carrier.intent(), observed);
            let json = String::from_utf8(bytes).unwrap();
            assert_eq!(json.lines().count(), 1);
            assert_eq!(json.matches("\"action\":").count(), 1);
            assert!(json.contains(&format!("\"action\":\"{label}\"")));
            assert!(json.contains(kind));
            assert!(json.contains("\"eventKind\":\"rawArrival\""));
        }

        let mut bytes = Vec::new();
        let pair = super::super::TrialSourcePair {
            formation: std::num::NonZeroU64::new(11).unwrap(),
            occurrence: std::num::NonZeroU64::new(12).unwrap(),
        };
        let fact = GameplayTrialFact {
            leg: match leg {
                Leg::Zero => TrialLeg::Zero,
                Leg::Impaired => TrialLeg::Impaired,
            },
            stamp: None,
            observation: TrialObservation::RetryDisposition {
                input: TrialInput {
                    event: super::super::TrialEvent::E0,
                    pair,
                    peer: Entity::from_bits(1),
                    player: 7,
                    epoch: 2,
                    input_sequence: 3,
                    target_tick: 1012,
                    action: Action::Move(-1),
                },
                arrival_ordinal: 13,
                original_arrival_ordinal: 10,
                disposition_tick: 1001,
                disposition: TrialDisposition::ExcludedRetry,
            },
        };
        row(
            &mut bytes,
            Sequenced {
                sequence: 4,
                observation: Observation::GameplayTrial(fact),
            },
        )
        .unwrap();
        let json = String::from_utf8(bytes).unwrap();
        for field in [
            "\"eventKind\":\"retryDisposition\"",
            "\"action\":\"left\"",
            "\"formationRef\":11",
            "\"occurrenceRef\":12",
            "\"arrivalOrdinal\":13",
            "\"originalArrivalOrdinal\":10",
        ] {
            assert!(json.contains(field), "{json}");
        }
        assert_eq!(json.matches("\"action\":").count(), 1);
    }
}
