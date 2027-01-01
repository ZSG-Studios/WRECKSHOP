#[test]
fn steady_initial_descriptor_preserves_ordinary_defaults() {
    use bevy::window::WindowPosition;

    let ordinary = default_window();
    let baseline = Window::default();
    assert_eq!(ordinary.title, "WRECKSHOP");
    assert!(matches!(ordinary.position, WindowPosition::Automatic));
    assert_eq!(ordinary.decorations, baseline.decorations);
    assert_eq!(ordinary.present_mode, baseline.present_mode);
    assert_eq!(
        (ordinary.physical_width(), ordinary.physical_height()),
        (baseline.physical_width(), baseline.physical_height())
    );
}
