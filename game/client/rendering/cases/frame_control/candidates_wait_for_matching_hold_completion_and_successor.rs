#[test]
fn candidates_wait_for_matching_hold_completion_and_successor() {
    let mut missing = held_control();
    missing.held_render.0.set(sample(200).into()).unwrap();
    missing.record(None);
    missing.record(Some(sample(202)));
    let previous = missing.record(Some(sample(203)));
    assert!(missing.select(previous, Some(sample(203))).is_none());
    assert_eq!(missing.pairs_started, 0);

    let mut wrong = held_control();
    let mut wrong_successor = sample(201);
    wrong_successor.app.pf1_frame = 202;
    wrong.record(Some(wrong_successor));
    assert!(!wrong.successor_seen);
    wrong
        .held_render
        .0
        .set(FrameKey {
            pf1: 199,
            ..sample(200).into()
        })
        .unwrap();
    wrong.record(Some(sample(201)));
    let previous = wrong.record(Some(sample(202)));
    assert!(wrong.select(previous, Some(sample(202))).is_none());
    assert_eq!(wrong.pairs_started, 0);

    let mut control = held_control();
    control.record(Some(sample(201)));
    assert!(
        control
            .select(Some(sample(201)), Some(sample(202)))
            .is_none()
    );
    control.held_render.0.set(sample(200).into()).unwrap();
    assert!(
        control
            .select(Some(sample(200)), Some(sample(201)))
            .is_none()
    );
    assert_eq!(control.pairs_started, 0);
    assert!(matches!(
        control.select(Some(sample(201)), Some(sample(202))),
        Some(ControlImage::First(0))
    ));
    assert!(matches!(
        control.select(Some(sample(202)), Some(sample(203))),
        Some(ControlImage::Second(0))
    ));
}
