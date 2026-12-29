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
