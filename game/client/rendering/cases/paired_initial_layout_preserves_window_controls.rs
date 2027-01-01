#[test]
fn paired_initial_layout_preserves_window_controls() {
    use bevy::window::{PresentMode, WindowPosition};

    let area = MeasuredPrimaryWorkArea {
        left: -160,
        top: 40,
        right: 2432,
        bottom: 800,
        dpi: 96,
        decorated_outer_width: 1296,
        decorated_outer_height: 758,
    };
    let stock = default_window();
    let mut a = stock.clone();
    let mut b = stock.clone();
    b.focused = false;
    b.present_mode = PresentMode::Immediate;

    apply_paired_initial_layout(&mut a, SteadyRole::A, area).unwrap();
    apply_paired_initial_layout(&mut b, SteadyRole::B, area).unwrap();
    assert_eq!(a.position, WindowPosition::At(IVec2::new(-160, 40)));
    assert_eq!(b.position, WindowPosition::At(IVec2::new(1136, 40)));
    assert!(a.decorations && b.decorations);
    assert_eq!(a.focused, stock.focused);
    assert!(!b.focused);
    assert_eq!(b.present_mode, PresentMode::Immediate);
    assert_eq!(a.resolution, stock.resolution);
    assert_eq!(b.resolution, stock.resolution);
    assert_eq!(b.visible, stock.visible);

    let tight = MeasuredPrimaryWorkArea { right: 2400, ..area };
    apply_paired_initial_layout(&mut b, SteadyRole::B, tight).unwrap();
    assert_eq!(b.position, WindowPosition::At(IVec2::new(1120, 40)));
    assert!(!b.decorations);

    let mut fallback = stock.clone();
    let too_small = MeasuredPrimaryWorkArea { right: 2399, ..area };
    assert!(apply_paired_initial_layout(&mut fallback, SteadyRole::A, too_small).is_err());
    fallback.resolution.set_scale_factor_override(Some(1.0));
    assert!(apply_paired_initial_layout(&mut fallback, SteadyRole::A, area).is_err());
    assert_eq!(fallback.position, stock.position);
    assert_eq!(fallback.decorations, stock.decorations);
    assert_eq!(fallback.focused, stock.focused);
}
