#[test]
fn native_clock_epoch_changes_after_gap() {
    let mut window = ClockWindow::default();
    window.observe(Entity::PLACEHOLDER, false);
    window.observe(Entity::PLACEHOLDER, true);
    let first = window.current.unwrap();
    window.observe(Entity::PLACEHOLDER, false);
    assert!(window.current.is_none());
    window.observe(Entity::PLACEHOLDER, true);
    assert_ne!(window.current.unwrap(), first);
}
