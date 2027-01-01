//! Passive selected-case observation. The fixture owner alone supplies selection.
use super::Authority;
use crate::server::live::AuthorityFact;
use bevy::prelude::Entity;
use lightyear::prelude::PeerId;

/// An explicit source-level case choice; never inferred from mode or file presence.
pub(crate) enum SlotObservationSelection {
    ContactDenial,
}

impl Authority {
    /// Selected policy setup is earlier than every original registration and
    /// simulation step. This is not an admission or a new observation proof.
    pub(super) fn contact_denial_policy_can_arm(&self) -> bool {
        !self.contact_denial_slots
            && self.peers.is_empty()
            && self.players.is_empty()
            && self.pending.is_none()
            && self.tick == 0
    }

    /// Called by the supervised case owner before the first registration.
    /// Rejection affects only observation availability, never admission or play.
    pub(crate) fn select_slot_observation(&mut self, _: SlotObservationSelection) -> bool {
        if self.contact_denial_slots || !self.peers.is_empty() {
            return false;
        }
        self.contact_denial_slots = true;
        true
    }

    pub(super) fn contact_denial_slot_fact(
        &self,
        peer: Entity,
        tick: u64,
        remote: PeerId,
    ) -> Option<AuthorityFact> {
        if !self.contact_denial_slots {
            return None;
        }
        let PeerId::Netcode(remote_id) = remote else {
            return None;
        };
        let id = self.peers.get(&peer)?.id;
        let player = self.players.get(&id.player)?;
        // `player.generation` counts one player's admissions and worker renewals;
        // `id.generation` counts all admissions. They identify different things.
        if player.owner == 0 {
            return None;
        }
        Some(AuthorityFact::GamePlayerSlot {
            peer,
            remote_id,
            player: id.player,
            epoch: id.generation,
            slot: u64::from(player.owner),
            tick,
        })
    }
}
