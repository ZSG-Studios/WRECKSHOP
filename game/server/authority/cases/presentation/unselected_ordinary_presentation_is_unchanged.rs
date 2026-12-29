#[test]
fn unselected_ordinary_presentation_is_unchanged() {
    same(project_state(None, VISIBLE, state()), state());
    same(project_state(None, WITHHELD, state()), state());
    same_cue(project_cue(None, VISIBLE, Some(cue())), cue());
    same_cue(project_cue(None, WITHHELD, Some(cue())), cue());
    assert!(project_cue(None, WITHHELD, None).is_none());
}
