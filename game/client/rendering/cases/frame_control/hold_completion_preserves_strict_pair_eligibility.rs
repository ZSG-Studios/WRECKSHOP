#[test]
fn hold_completion_preserves_strict_pair_eligibility() {
    let mut control = held_control();
    control.held_render.0.set(sample(200).into()).unwrap();
    control.record(Some(sample(201)));
    assert!(matches!(
        control.select(Some(sample(201)), Some(sample(202))),
        Some(ControlImage::First(0))
    ));
    let mut fixed = sample(203);
    fixed.app.fixed_visits = 1;
    assert!(control.select(Some(sample(202)), Some(fixed)).is_none());
    assert!(!control.end_update(203, None));
    assert_eq!(control.pairs_started, 1);
    assert!(control.first.is_none());
    assert!(!control.selected);

    // The diagnostic observes the frozen boundary without admitting another request.
    control.extracted.0.store(359, Ordering::Relaxed);
    assert!(!control.end_update(204, None));
    assert_eq!(control.cutoff_extraction(), None);
    control.extracted.0.store(360, Ordering::Relaxed);
    assert!(
        control
            .select(Some(sample(204)), Some(sample(205)))
            .is_none()
    );
    assert!(control.end_update(205, Some("ordinary_request_priority")));
    assert_eq!(control.cutoff_extraction(), Some(360));
    assert_eq!(control.pairs_started, 1);
    assert!(!control.end_update(206, None));

    // A first admitted at 359 still needs its successor rejection after cutoff.
    let mut control = held_control();
    control.held_render.0.set(sample(200).into()).unwrap();
    control.record(Some(sample(201)));
    control.extracted.0.store(359, Ordering::Relaxed);
    assert!(matches!(
        control.select(Some(sample(201)), Some(sample(202))),
        Some(ControlImage::First(0))
    ));
    control.extracted.0.store(360, Ordering::Relaxed);
    assert!(!control.end_update(202, None));
    assert!(control.first.is_some());
    assert!(control.select(Some(sample(202)), Some(sample(203))).is_none());
    assert!(control.end_update(203, None));
    assert!(control.first.is_none());
    assert_eq!(control.cutoff_extraction(), Some(360));
    assert_eq!(control.pairs_started, 1);
    assert!(!control.end_update(204, None));

    // A second capture selected at 359 wins even if extraction reaches 360
    // before end_update observes the same app frame.
    let mut control = held_control();
    control.held_render.0.set(sample(200).into()).unwrap();
    control.record(Some(sample(201)));
    assert!(matches!(
        control.select(Some(sample(201)), Some(sample(202))),
        Some(ControlImage::First(0))
    ));
    control.extracted.0.store(359, Ordering::Relaxed);
    assert!(matches!(
        control.select(Some(sample(202)), Some(sample(203))),
        Some(ControlImage::Second(0))
    ));
    control.extracted.0.store(360, Ordering::Relaxed);
    assert!(control.end_update(203, None));
    assert!(control.selected);
    assert_eq!(control.pairs_started, 1);
    assert_eq!(control.cutoff_extraction(), None);
}
