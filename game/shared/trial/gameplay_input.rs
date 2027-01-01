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

    include!("cases/gameplay_input/setup_and_unavailable_motion_remain_distinct.rs");

    include!("cases/gameplay_input/repeated_projection_preserves_each_real_occurrence.rs");
}

#[cfg(all(test, feature = "client"))]
fn assert_unavailable_replay_route() {
    use super::{Action, AppendResult, FormedTrialIntent, Recent, TrialRequest};
    use crate::shared::networking::TrialPayload;
    let mut source = super::TrialSource::<0>::new();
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

#[cfg(all(test, feature = "client", not(feature = "test-incompatible-client")))]
include!("cases/gameplay_input/unavailable_replay_keeps_actual_route.rs");
#[cfg(all(test, feature = "test-incompatible-client"))]
include!("cases/gameplay_input/incompatible-client/unavailable_replay_keeps_actual_route.rs");
