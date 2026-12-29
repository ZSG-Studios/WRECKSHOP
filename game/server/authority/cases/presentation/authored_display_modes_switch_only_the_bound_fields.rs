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
