use bevy::prelude::*;
use std::{collections::BTreeMap, fmt::Write};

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
        let entry = RosterPlayer {
            peer,
            epoch,
            requested_display_name: profiles.0.get(&player).cloned(),
        };
        if self.0.get(&player) != Some(&entry)
            && let Some(line) = roster_line(player, &entry)
        {
            eprintln!("{line}");
        }
        self.0.insert(player, entry);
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

// Bytes of a requested name that reach the log.
const LOGGED_NAME_BYTES: usize = 64;

/// The Host log line for a named player. Every byte of the name except an ASCII
/// letter, a digit or `-` is written as `%XX`, so a name cannot add a line, a
/// field or a marker that a log reader looks for.
fn roster_line(player: u64, entry: &RosterPlayer) -> Option<String> {
    let name = &entry.requested_display_name.as_ref()?.0;
    let mut line = format!(
        "roster_join player={player} epoch={} name_bytes={} requested_name=",
        entry.epoch,
        name.len()
    );
    for &byte in name.as_bytes().iter().take(LOGGED_NAME_BYTES) {
        if byte.is_ascii_alphanumeric() || byte == b'-' {
            line.push(char::from(byte));
        } else {
            let _ = write!(line, "%{byte:02X}");
        }
    }
    Some(line)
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

#[cfg(test)]
mod tests {
    use super::*;

    include!("cases/profiles/roster_join_line_keeps_a_name_to_one_field.rs");
}
