#[test]
fn exact_staged_run_and_mode_are_required() {
    let good = staged_run();
    assert!(workspace_at(good, Mode::Zero).is_ok());
    assert!(workspace_at(good, Mode::Impaired).is_err());
}
