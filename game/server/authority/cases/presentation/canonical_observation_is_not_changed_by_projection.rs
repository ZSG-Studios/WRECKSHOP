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
