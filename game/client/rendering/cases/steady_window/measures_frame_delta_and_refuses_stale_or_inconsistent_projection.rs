#[test]
fn measures_frame_delta_and_refuses_stale_or_inconsistent_projection() {
    let work = Rect { left: FIT.left, top: FIT.top, right: FIT.right, bottom: FIT.bottom };
    let frame = Rect { left: -8, top: -30, right: 1288, bottom: 728 };
    let measured = projection_from_metrics(work, work, frame, 96).unwrap();
    assert_eq!(measured, FIT);
    assert_eq!(require_matching_projection(FIT, measured), Ok(FIT));
    assert!(require_matching_projection(
        FIT, MeasuredPrimaryWorkArea { right: FIT.right + 1, ..measured },
    ).is_err());
    assert!(require_matching_projection(
        FIT, MeasuredPrimaryWorkArea { decorated_outer_height: 757, ..measured },
    ).is_err());
    assert!(projection_from_metrics(Rect { right: work.right + 1, ..work }, work, frame, 96).is_err());
    assert!(projection_from_metrics(work, work, Rect::default(), 96).is_err());
}
