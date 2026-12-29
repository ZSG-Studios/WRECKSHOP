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
