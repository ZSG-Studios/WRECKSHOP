//! Passive public game connection identity, only armed by selected D29 startup.
use super::capture::Capture;
use bevy::prelude::*;
use lightyear::prelude::{Connected, LocalId, PeerId, client::NetcodeClient};

#[derive(Resource, Default)]
struct OriginalOccurrence {
    seen: Option<(u64, u64)>,
    ambiguous: bool,
}
#[derive(Debug, PartialEq, Eq)]
enum Decision {
    None,
    First,
    Ambiguous,
}
impl OriginalOccurrence {
    fn observe(&mut self, identity: (u64, u64), added: bool) -> Decision {
        if self.ambiguous {
            return Decision::None;
        }
        match self.seen {
            None => {
                self.seen = Some(identity);
                Decision::First
            }
            Some(old) if old == identity && !added => Decision::None,
            Some(_) => {
                self.ambiguous = true;
                Decision::Ambiguous
            }
        }
    }
    fn conflict(&mut self) -> Decision {
        if self.ambiguous {
            Decision::None
        } else {
            self.ambiguous = true;
            Decision::Ambiguous
        }
    }
}
pub(super) fn arm(app: &mut App) {
    app.init_resource::<OriginalOccurrence>()
        .add_systems(Update, observe);
}
fn observe(
    endpoints: Query<(Entity, Option<&LocalId>, Ref<Connected>), With<NetcodeClient>>,
    mut state: ResMut<OriginalOccurrence>,
    mut capture: Option<ResMut<Capture>>,
) {
    let mut connected = endpoints.iter();
    let Some((entity, local, added)) = connected.next() else {
        return;
    };
    let (decision, identity) = if connected.next().is_some() {
        (state.conflict(), None)
    } else if let Some(LocalId(PeerId::Netcode(id))) = local {
        let pair = (entity.to_bits(), *id);
        (state.observe(pair, added.is_added()), Some(pair))
    } else if state.seen.is_some() {
        (state.conflict(), None)
    } else {
        return;
    };
    // Missing or saturated capture stays unavailable. No retry, action or wait.
    if let Some(capture) = capture.as_mut() {
        match (decision, identity) {
            (Decision::First, Some((entity, id))) => capture.game_peer_connected(entity, id),
            (Decision::Ambiguous, _) => capture.game_peer_ambiguous(),
            _ => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn original_connected_identity_is_observed_once() {
        include!("cases/peer_observation/original_connected_identity_is_observed_once.rs")
    }
    #[test]
    fn same_entity_reconnection_is_not_an_original_occurrence() {
        include!("cases/peer_observation/same_entity_reconnection_is_not_an_original_occurrence.rs")
    }
    #[test]
    fn changed_entity_or_identity_is_unavailable() {
        include!("cases/peer_observation/changed_entity_or_identity_is_unavailable.rs")
    }
    #[test]
    fn full_width_public_identity_and_conflict_are_bounded() {
        include!("cases/peer_observation/full_width_public_identity_and_conflict_are_bounded.rs")
    }
}
