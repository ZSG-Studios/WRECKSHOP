#[test]
fn disconnect_invalidates_pending_and_control() {
    let (mut a, p) = fixture(7);
    let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
    a.disconnect(p);
    assert_eq!(a.owner(), None);
    assert!(
        a.decide(&request, request.envelope, expected(request.record), 1, 1)
            .is_err()
    );
}
