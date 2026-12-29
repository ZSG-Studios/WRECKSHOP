#[test]
fn ordinary_and_unstaged_workspaces_cannot_select() {
    for cwd in ordinary_and_unstaged_runs() {
        assert!(workspace_at(cwd, Mode::Zero).is_err());
    }
}
