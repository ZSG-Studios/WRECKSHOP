#[test]
fn exact_modes_and_window() {
    let mut plan = checked_window(Mode::Zero);
    plan.final_tick -= 1;
    assert!(plan.check_window().is_err());
}
