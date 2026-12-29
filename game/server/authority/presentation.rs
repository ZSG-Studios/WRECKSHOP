//! Ordinary game presentation, independent of addon grants and canonical state.
use bevy::prelude::Resource;

use crate::shared::networking::{ConfirmedState, ContactCue};

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(in crate::server) enum ViewMode {
    Visible,
    PositionHidden,
    ContactHidden,
}

/// The owning game session supplies its explicit stable public player binding.
/// Mode changes never choose a player from an owner, peer, process or clock.
#[derive(Resource)]
pub(in crate::server) struct ViewerPresentation {
    player: u64,
    mode: ViewMode,
}
impl ViewerPresentation {
    pub(in crate::server) fn new(player: u64, mode: ViewMode) -> Self {
        Self { player, mode }
    }
    pub(in crate::server) fn player(&self) -> u64 {
        self.player
    }
    pub(in crate::server) fn set_mode(&mut self, mode: ViewMode) {
        self.mode = mode;
    }
}

pub(super) fn project_state(
    view: Option<&ViewerPresentation>,
    recipient_player: u64,
    mut canonical: ConfirmedState,
) -> ConfirmedState {
    if let Some(view) = view.filter(|view| view.player == recipient_player) {
        match view.mode {
            ViewMode::Visible => {}
            ViewMode::PositionHidden => canonical.position_mm = [0; 3],
            ViewMode::ContactHidden => canonical.contacts = 0,
        }
    }
    canonical
}

/// Only filters an already genuine current cue from the existing publisher.
/// No cue creation, acknowledgement, history, buffering or replay lives here.
pub(super) fn project_cue(
    view: Option<&ViewerPresentation>,
    recipient_player: u64,
    current: Option<ContactCue>,
) -> Option<ContactCue> {
    current.filter(|_| {
        view.is_none_or(|view| {
            view.player != recipient_player || view.mode != ViewMode::ContactHidden
        })
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    const VISIBLE: u64 = 7;
    const WITHHELD: u64 = 52;
    fn state() -> ConfirmedState {
        ConfirmedState {
            tick: 5132,
            body_id: 1,
            position_mm: [-60, 0, 0],
            owner: Some(VISIBLE),
            revision: 55,
            contacts: 3,
        }
    }
    fn cue() -> ContactCue {
        ContactCue {
            epoch: 4,
            tick: 5118,
            id: 19,
        }
    }
    fn same(actual: ConfirmedState, wanted: ConfirmedState) {
        assert_eq!(actual.tick, wanted.tick);
        assert_eq!(actual.body_id, wanted.body_id);
        assert_eq!(actual.position_mm, wanted.position_mm);
        assert_eq!(actual.owner, wanted.owner);
        assert_eq!(actual.revision, wanted.revision);
        assert_eq!(actual.contacts, wanted.contacts);
    }
    fn same_cue(actual: Option<ContactCue>, wanted: ContactCue) {
        let actual = actual.expect("genuine current cue was withheld from the visible player");
        assert_eq!(actual.epoch, wanted.epoch);
        assert_eq!(actual.tick, wanted.tick);
        assert_eq!(actual.id, wanted.id);
    }
    #[test]
    fn only_explicit_player_loses_position() {
        include!("cases/presentation/only_explicit_player_loses_position.rs")
    }
    #[test]
    fn hidden_contact_preserves_visible_player_state_and_genuine_cue() {
        include!("cases/presentation/hidden_contact_preserves_visible_player_state_and_genuine_cue.rs")
    }
    #[test]
    fn canonical_observation_is_not_changed_by_projection() {
        include!("cases/presentation/canonical_observation_is_not_changed_by_projection.rs")
    }
    #[test]
    fn restoring_view_requires_an_actual_current_cue() {
        include!("cases/presentation/restoring_view_requires_an_actual_current_cue.rs")
    }
    #[test]
    fn ownership_never_retargets_the_bound_viewer() {
        include!("cases/presentation/ownership_never_retargets_the_bound_viewer.rs")
    }
    #[test]
    fn unselected_ordinary_presentation_is_unchanged() {
        include!("cases/presentation/unselected_ordinary_presentation_is_unchanged.rs")
    }
    #[test]
    fn authored_display_modes_switch_only_the_bound_fields() {
        include!("cases/presentation/authored_display_modes_switch_only_the_bound_fields.rs")
    }
}
