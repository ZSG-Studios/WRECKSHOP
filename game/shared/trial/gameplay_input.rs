//! One selected application value. The variant records the actual caller branch.
use super::{AppendKind, InputIntent, TrialCarrier};

#[derive(serde::Serialize, serde::Deserialize)]
pub(crate) enum GameplayInput {
    Setup(InputIntent),
    Motion(AppendKind, TrialCarrier),
}

impl GameplayInput {
    pub(crate) fn route(&self) -> Option<AppendKind> {
        match self {
            Self::Setup(_) => None,
            Self::Motion(kind, _) => Some(*kind),
        }
    }
}

// Invoke once at module scope alongside the selected client's registration function.
// Neither role needs another queue or a second representation of the action.
#[cfg(feature = "client")]
macro_rules! bind_gameplay_input {
    ($register:path) => {
        impl $crate::shared::networking::TrialPayload for $crate::shared::trial::GameplayInput {
            fn register_selected(app: &mut ::bevy::prelude::App) {
                let register: fn(&mut ::bevy::prelude::App) = $register;
                register(app);
            }

            fn setup(input: $crate::shared::networking::InputIntent) -> Self {
                Self::Setup(input)
            }

            fn motion(
                kind: $crate::shared::trial::AppendKind,
                value: $crate::shared::trial::TrialCarrier,
            ) -> Self {
                Self::Motion(kind, value)
            }
        }
    };
}
#[cfg(feature = "client")]
pub(crate) use bind_gameplay_input;

#[cfg(test)]
mod tests {
    use super::super::{Action, AppendKind, TrialLedger};
    use super::*;
    #[cfg(feature = "client")]
    use crate::shared::networking::TrialPayload;

    fn right() -> InputIntent {
        InputIntent {
            epoch: 1,
            sequence: 2,
            target_tick: 1012,
            action: Action::Move(1),
        }
    }

    fn motion(kind: AppendKind, value: TrialCarrier) -> GameplayInput {
        #[cfg(feature = "client")]
        return GameplayInput::motion(kind, value);
        #[cfg(not(feature = "client"))]
        return GameplayInput::Motion(kind, value);
    }

    #[test]
    fn setup_and_unavailable_motion_remain_distinct() {
        let take = InputIntent {
            sequence: 1,
            action: Action::Take,
            ..right()
        };
        #[cfg(feature = "client")]
        let setup = GameplayInput::setup(take);
        #[cfg(not(feature = "client"))]
        let setup = GameplayInput::Setup(take);
        assert!(matches!(setup, GameplayInput::Setup(value) if value == take));
        assert_eq!(setup.route(), None);
        let missing = motion(
            AppendKind::Original,
            TrialCarrier::EvidenceUnavailable(right()),
        );
        assert!(
            matches!(missing, GameplayInput::Motion(AppendKind::Original, TrialCarrier::EvidenceUnavailable(value)) if value == right())
        );
    }

    #[test]
    fn repeated_projection_preserves_each_real_occurrence() {
        let mut source = TrialLedger::new();
        let root = source.form_result(0, right(), 996).unwrap();
        for (kind, ordinal) in [(AppendKind::Original, 1), (AppendKind::Retry, 2)] {
            let value = source.begin(right(), Some(root), kind);
            for _ in 0..2 {
                let GameplayInput::Motion(route, copy) = motion(kind, value.owned_for_append())
                else {
                    panic!("lost motion")
                };
                assert_eq!(route, kind);
                let label = copy.provenance().unwrap();
                assert_eq!(copy.intent(), &right());
                assert_eq!(label.event, 0);
                assert_eq!(label.kind, kind);
                assert_eq!(label.pair.formation, root);
                assert_eq!(label.pair.occurrence.get(), ordinal);
            }
        }
        assert_eq!(source.ledger().attempts().count(), 2);
        assert!(source.ledger().attempts().all(|a| a.completion.is_none()));
    }
}

#[cfg(all(test, feature = "client"))]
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
