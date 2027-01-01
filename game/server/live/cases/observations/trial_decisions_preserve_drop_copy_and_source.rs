#[test]
fn trial_decisions_preserve_drop_copy_and_source() {
    use crate::shared::trial::{local_fixture::SourceResult, timeline::EventId, trial_ledger::Stamp};
    use std::num::NonZeroU64;

    for (leg, event, action, expected) in [
        (
            Leg::Impaired,
            EventId::E0,
            Action::Move(1),
            Some(
                "\"dropped\":false,\"plannedOriginal\":{\"releaseOrdinal\":3,\"plannedReleaseTick\":1007},\"plannedCopy\":{\"releaseOrdinal\":4,\"plannedReleaseTick\":1008}",
            ),
        ),
        (
            Leg::Impaired,
            EventId::E2,
            Action::Move(1),
            Some("\"dropped\":true,\"plannedOriginal\":null,\"plannedCopy\":null"),
        ),
        (
            Leg::Zero,
            EventId::E2,
            Action::Move(1),
            Some(
                "\"dropped\":false,\"plannedOriginal\":{\"releaseOrdinal\":2,\"plannedReleaseTick\":1002},\"plannedCopy\":null",
            ),
        ),
        (Leg::Impaired, EventId::E2, Action::Move(-1), None),
    ] {
        let mut host = HostTrial::new(leg, 1000).unwrap();
        let tick = 1000 + u64::from(event.source_offset());
        let intent = InputIntent {
            epoch: 2,
            sequence: 3 + u64::from(event.source_offset()),
            target_tick: 1000 + u64::from(event.target_offset()),
            action,
        };
        let mut client = TrialLedger::new();
        let carrier = if expected.is_some() {
            let mut root = None;
            for offset in 0..=event.source_offset() {
                root = Some(
                    client
                        .form_result(
                            offset,
                            InputIntent {
                                sequence: 3 + u64::from(offset),
                                target_tick: 1012 + u64::from(offset),
                                ..intent
                            },
                            996 + u64::from(offset),
                        )
                        .unwrap(),
                );
            }
            client.begin(intent, root, AppendKind::Original)
        } else {
            TrialCarrier::EvidenceUnavailable(intent)
        };

        let mut bytes = Vec::new();
        let mut sequence = 0;
        let mut emit = |fact| {
            let AuthorityFact::GameplayTrial(fact) = fact else {
                panic!("expected trial fact")
            };
            sequence += 1;
            row(
                &mut bytes,
                Sequenced {
                    sequence,
                    observation: Observation::GameplayTrial(fact),
                },
            )
            .unwrap();
        };
        let mut order = 0;
        let mut stamp = || {
            order += 1;
            Some(Stamp {
                order: NonZeroU64::new(order).unwrap(),
                tick,
            })
        };
        for ordinal in [11, 12] {
            let raw = host.record_raw(
                LocalAction {
                    carrier: carrier.owned_for_append(),
                    context: OrdinaryContext {
                        peer: Entity::from_bits(1),
                        reliable: false,
                    },
                },
                NonZeroU64::new(ordinal),
                tick,
                Some(7),
                stamp(),
                &mut emit,
            );
            let result = host.at_source(event, tick, raw, &mut stamp, &mut emit);
            match (ordinal, expected, result) {
                (11, Some(_), SourceResult::Dropped(value))
                    if leg == Leg::Impaired && event == EventId::E2 =>
                {
                    assert_eq!(*value.carrier.intent(), intent);
                }
                (11, Some(_), SourceResult::Retained)
                    if leg != Leg::Impaired || event != EventId::E2 => {}
                (12, _, SourceResult::Immediate(value))
                | (11, None, SourceResult::Immediate(value)) => {
                    assert_eq!(*value.carrier.intent(), intent);
                }
                _ => panic!("unexpected source result at ordinal {ordinal}"),
            }
        }

        let json = String::from_utf8(bytes).unwrap();
        let mut decisions = json.lines().filter(|line| line.contains("\"eventKind\":\"decision\""));
        if let Some(expected) = expected {
            let decision = decisions.next().expect("original decision");
            assert!(decision.contains(expected), "{decision}");
            assert!(decision.contains("\"originalArrivalOrdinal\":11"));
            assert!(decision.contains(&format!("\"decisionTick\":{tick}")));
            assert!(decision.contains("\"action\":\"right\""));
        }
        assert!(decisions.next().is_none(), "{json}");
    }
}
