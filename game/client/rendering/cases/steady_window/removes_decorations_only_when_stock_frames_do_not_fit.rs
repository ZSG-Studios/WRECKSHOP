#[test]
fn removes_decorations_only_when_stock_frames_do_not_fit() {
    let tight = MeasuredPrimaryWorkArea { right: 2400, ..FIT };
    let a = window(SteadyRole::A, tight).unwrap();
    let b = window(SteadyRole::B, tight).unwrap();
    assert!(!a.decorations && !b.decorations);
    assert_eq!(a.position, WindowPosition::At(IVec2::new(-160, 40)));
    assert_eq!(b.position, WindowPosition::At(IVec2::new(1120, 40)));
}
