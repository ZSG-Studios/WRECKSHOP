#[test]
fn decorated_exact_fit_uses_disjoint_initial_positions() {
    for (role, x) in [(SteadyRole::A, -160), (SteadyRole::B, 1136)] {
        let window = window(role, FIT).unwrap();
        assert_eq!(window.position, WindowPosition::At(IVec2::new(x, 40)));
        assert!(window.decorations);
        assert_eq!(window.mode, WindowMode::Windowed);
        assert_eq!(window.present_mode, PresentMode::Fifo);
        assert_eq!((window.physical_width(), window.physical_height()), (1280, 720));
        assert_eq!(window.resolution.scale_factor_override(), None);
    }
}
