{
    let mut view = ViewerPresentation::new(WITHHELD, ViewMode::ContactHidden);
    assert!(project_cue(Some(&view), WITHHELD, Some(cue())).is_none());
    view.set_mode(ViewMode::Visible);
    same(project_state(Some(&view), WITHHELD, state()), state());
    assert!(project_cue(Some(&view), WITHHELD, None).is_none());
    same_cue(project_cue(Some(&view), WITHHELD, Some(cue())), cue());
    assert_eq!(view.player(), WITHHELD);
}
