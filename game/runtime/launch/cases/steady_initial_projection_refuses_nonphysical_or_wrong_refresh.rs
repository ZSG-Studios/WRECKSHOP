#[test]
fn steady_initial_projection_refuses_nonphysical_or_wrong_refresh() {
    let monitor = Rect { left: 0, top: 0, right: 2560, bottom: 1440 };
    let mut mode = DisplayMode::current();
    assert_eq!(u16::from_ne_bytes(mode.bytes[68..70].try_into().unwrap()), 220);
    assert_eq!(&mode.bytes[70..72], &[0, 0]);
    assert!(!mode_matches_primary(&mode, monitor));
    for (offset, value) in [(72, MODE_EXTENT_AND_REFRESH), (172, 2560), (176, 1440), (184, 144)] {
        mode.bytes[offset..offset + 4].copy_from_slice(&value.to_ne_bytes());
    }
    assert!(mode_matches_primary(&mode, monitor));
    mode.bytes[184..188].copy_from_slice(&120_u32.to_ne_bytes());
    assert!(!mode_matches_primary(&mode, monitor));
    mode.bytes[184..188].copy_from_slice(&144_u32.to_ne_bytes());
    assert!(!mode_matches_primary(&mode, Rect { right: 2048, ..monitor }));
}
