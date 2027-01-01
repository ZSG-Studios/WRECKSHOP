#[test]
fn refuses_ineligible_projection_without_a_window() {
    for work in [
        MeasuredPrimaryWorkArea { right: 2399, ..FIT },
        MeasuredPrimaryWorkArea { bottom: 759, ..FIT },
        MeasuredPrimaryWorkArea { dpi: 120, ..FIT },
        MeasuredPrimaryWorkArea { decorated_outer_width: 1279, ..FIT },
    ] {
        assert!(window(SteadyRole::A, work).is_err());
        assert!(window(SteadyRole::B, work).is_err());
    }
}
