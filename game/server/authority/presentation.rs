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
        let view = ViewerPresentation::new(WITHHELD, ViewMode::PositionHidden);
        let canonical = ConfirmedState {
            tick: 5050,
            position_mm: [-80, 0, 0],
            contacts: 2,
            ..state()
        };
        same(project_state(Some(&view), VISIBLE, canonical), canonical);
        same(
            project_state(Some(&view), WITHHELD, canonical),
            ConfirmedState {
                position_mm: [0; 3],
                ..canonical
            },
        );
        same_cue(project_cue(Some(&view), WITHHELD, Some(cue())), cue());
    }
    #[test]
    fn hidden_contact_preserves_visible_player_state_and_genuine_cue() {
        let view = ViewerPresentation::new(WITHHELD, ViewMode::ContactHidden);
        let canonical = state();
        same(project_state(Some(&view), VISIBLE, canonical), canonical);
        same(
            project_state(Some(&view), WITHHELD, canonical),
            ConfirmedState {
                contacts: 0,
                ..canonical
            },
        );
        same_cue(project_cue(Some(&view), VISIBLE, Some(cue())), cue());
        assert!(project_cue(Some(&view), WITHHELD, Some(cue())).is_none());
    }
    #[test]
    fn canonical_observation_is_not_changed_by_projection() {
        let canonical = state();
        for mode in [
            ViewMode::Visible,
            ViewMode::PositionHidden,
            ViewMode::ContactHidden,
        ] {
            let view = ViewerPresentation::new(WITHHELD, mode);
            let _ = project_state(Some(&view), WITHHELD, canonical);
            same(canonical, state());
        }
    }
    #[test]
    fn restoring_view_requires_an_actual_current_cue() {
        let mut view = ViewerPresentation::new(WITHHELD, ViewMode::ContactHidden);
        assert!(project_cue(Some(&view), WITHHELD, Some(cue())).is_none());
        view.set_mode(ViewMode::Visible);
        same(project_state(Some(&view), WITHHELD, state()), state());
        assert!(project_cue(Some(&view), WITHHELD, None).is_none());
        same_cue(project_cue(Some(&view), WITHHELD, Some(cue())), cue());
        assert_eq!(view.player(), WITHHELD);
    }
    #[test]
    fn ownership_never_retargets_the_bound_viewer() {
        let view = ViewerPresentation::new(WITHHELD, ViewMode::PositionHidden);
        for owner in [Some(VISIBLE), Some(WITHHELD), None] {
            let canonical = ConfirmedState { owner, ..state() };
            same(project_state(Some(&view), VISIBLE, canonical), canonical);
            assert_eq!(
                project_state(Some(&view), WITHHELD, canonical).position_mm,
                [0; 3]
            );
            assert_eq!(view.player(), WITHHELD);
        }
    }
    #[test]
    fn unselected_ordinary_presentation_is_unchanged() {
        same(project_state(None, VISIBLE, state()), state());
        same(project_state(None, WITHHELD, state()), state());
        same_cue(project_cue(None, VISIBLE, Some(cue())), cue());
        same_cue(project_cue(None, WITHHELD, Some(cue())), cue());
        assert!(project_cue(None, WITHHELD, None).is_none());
    }
    #[test]
    fn authored_display_modes_switch_only_the_bound_fields() {
        let mut view = ViewerPresentation::new(WITHHELD, ViewMode::Visible);
        let position_sample = ConfirmedState {
            tick: 5050,
            position_mm: [-80, 0, 0],
            contacts: 2,
            ..state()
        };
        view.set_mode(ViewMode::PositionHidden);
        same(
            project_state(Some(&view), VISIBLE, position_sample),
            position_sample,
        );
        same(
            project_state(Some(&view), WITHHELD, position_sample),
            ConfirmedState {
                position_mm: [0; 3],
                ..position_sample
            },
        );
        view.set_mode(ViewMode::ContactHidden);
        same(project_state(Some(&view), VISIBLE, state()), state());
        same(
            project_state(Some(&view), WITHHELD, state()),
            ConfirmedState {
                contacts: 0,
                ..state()
            },
        );
        same_cue(project_cue(Some(&view), VISIBLE, Some(cue())), cue());
        assert!(project_cue(Some(&view), WITHHELD, Some(cue())).is_none());
        view.set_mode(ViewMode::Visible);
        let restored = ConfirmedState {
            tick: 5225,
            position_mm: [100, 0, 0],
            revision: 71,
            ..state()
        };
        same(project_state(Some(&view), WITHHELD, restored), restored);
        assert!(project_cue(Some(&view), WITHHELD, None).is_none());
    }
}
