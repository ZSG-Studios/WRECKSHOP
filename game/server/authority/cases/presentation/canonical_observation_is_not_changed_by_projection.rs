{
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
