use bevy::prelude::*;
use std::collections::BTreeMap;

use crate::server::{live::AuthorityFact, simulation::Phase};

/// Display metadata from trusted local setup. Never identifies the player.
#[derive(Clone, Debug, Eq, PartialEq)]
pub(crate) struct RequestedDisplayName(pub(crate) String);

/// Requested profiles keyed only by stable player ID.
#[derive(Resource, Default)]
pub(crate) struct RequestedProfiles(pub(crate) BTreeMap<u64, RequestedDisplayName>);

#[derive(Clone, Debug, Eq, PartialEq)]
pub(crate) struct RosterPlayer {
    pub(crate) peer: Entity,
    pub(crate) epoch: u64,
    pub(crate) requested_display_name: Option<RequestedDisplayName>,
}

/// Live ordinary roster, independent of the diagnostic sink and authority state.
#[derive(Resource, Default)]
pub(crate) struct SessionRoster(BTreeMap<u64, RosterPlayer>);

impl SessionRoster {
    pub(crate) fn player(&self, stable_id: u64) -> Option<&RosterPlayer> {
        self.0.get(&stable_id)
    }

    fn activate(&mut self, profiles: &RequestedProfiles, player: u64, peer: Entity, epoch: u64) {
        self.0.insert(
            player,
            RosterPlayer {
                peer,
                epoch,
                requested_display_name: profiles.0.get(&player).cloned(),
            },
        );
    }

    fn retire(&mut self, player: u64, peer: Entity, epoch: u64) {
        if self
            .player(player)
            .is_some_and(|entry| entry.peer == peer && entry.epoch == epoch)
        {
            self.0.remove(&player);
        }
    }
}

pub(in crate::server) fn install(app: &mut App) {
    app.init_resource::<SessionRoster>()
        .add_systems(FixedUpdate, observe_joins.after(Phase::Publish));
}

fn observe_joins(
    profiles: Res<RequestedProfiles>,
    mut roster: ResMut<SessionRoster>,
    mut facts: MessageReader<AuthorityFact>,
) {
    for fact in facts.read() {
        match *fact {
            AuthorityFact::AdmittedPeer {
                player,
                peer,
                epoch,
            }
            | AuthorityFact::PeerActivated {
                player,
                peer,
                epoch,
                ..
            }
            | AuthorityFact::NativePeerActivated {
                player,
                peer,
                epoch,
                ..
            } => roster.activate(&profiles, player, peer, epoch),
            AuthorityFact::RetiredPeer {
                player,
                peer,
                epoch,
                ..
            } => roster.retire(player, peer, epoch),
            AuthorityFact::PeerRetiredObserved { retirement, .. }
            | AuthorityFact::NativePeerRetired { retirement, .. } => {
                roster.retire(retirement.player, retirement.peer, retirement.epoch);
            }
            _ => {}
        }
    }
}
