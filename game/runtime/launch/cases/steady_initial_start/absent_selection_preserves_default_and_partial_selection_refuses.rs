#[test]
fn absent_selection_preserves_default_and_partial_selection_refuses() {
    let (request, original, placement) = fixture(Role::A);
    assert!(select(None, &original, None).unwrap().is_none());
    assert!(select(Some(request), &original, None).is_err());
    assert!(select(None, &original, Some(placement)).is_err());
    assert!(select(Some(request), &original, Some(placement)).unwrap().is_some());
    let crossed = InitialWindow { capture: 14, ..placement };
    assert!(select(Some(request), &original, Some(crossed)).is_err());
    let wrong_pid = InitialWindow { pid: placement.pid.saturating_add(1), ..placement };
    assert!(select(Some(request), &original, Some(wrong_pid)).is_err());
}
