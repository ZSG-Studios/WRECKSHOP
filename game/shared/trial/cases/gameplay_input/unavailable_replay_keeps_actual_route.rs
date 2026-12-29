#[test]
fn unavailable_replay_keeps_actual_route() {
    use super::{Action, AppendResult, FormedTrialIntent, Recent, TrialRequest, TrialSource};
    use crate::shared::networking::TrialPayload;
    let mut source = TrialSource::<0>::new();
    let mut recent = Recent::default();
    let mut seen = Vec::new();
    for event in 0..2 {
        let input = InputIntent {
            epoch: 1,
            sequence: 2 + u64::from(event),
            target_tick: 1012 + u64::from(event),
            action: Action::Move(1),
        };
        let formed = FormedTrialIntent::from_result(input, source.form_result(event, input, 996));
        recent.submit(
            TrialRequest::Authored(formed),
            &mut source,
            |_| panic!("unexpected setup"),
            |kind, value| {
                let item = GameplayInput::motion(kind, value.owned_for_append());
                let route = item.route();
                let GameplayInput::Motion(_, TrialCarrier::EvidenceUnavailable(intent)) = item
                else {
                    panic!("expected lost witness")
                };
                seen.push((route, intent.sequence));
                Some(AppendResult::Appended)
            },
        );
    }
    assert_eq!(
        seen,
        [
            (Some(AppendKind::Original), 2),
            (Some(AppendKind::Retry), 2),
            (Some(AppendKind::Original), 3)
        ]
    );
    assert_eq!(source.losses().unavailable_pairs, 3);
    assert!(!source.locally_accounted());
}
