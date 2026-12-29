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
