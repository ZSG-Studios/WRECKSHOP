#[test]
fn canonical_observation_is_not_changed_by_projection() {
    // Each mode withholds its one field and passes every other value through.
    let hidden_position = ConfirmedState {
        position_mm: [0; 3],
        ..state()
    };
    let hidden_contact = ConfirmedState {
        contacts: 0,
        ..state()
    };
    for (mode, wanted) in [
        (ViewMode::Visible, state()),
        (ViewMode::PositionHidden, hidden_position),
        (ViewMode::ContactHidden, hidden_contact),
    ] {
        let view = ViewerPresentation::new(WITHHELD, mode);
        same(project_state(Some(&view), WITHHELD, state()), wanted);
    }
}
