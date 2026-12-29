#[test]
fn unmatched_or_stale_pose_credit_keeps_real_physics_revision() {
    let (mut a, peer) = fixture(7);
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    a.decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    let revision = a.revision();
    a.observe_pose(735).unwrap(); // Does not match the validated next pose 740.
    assert_eq!(a.revision(), revision + 1);
    a.observe_pose(740).unwrap(); // Credit was consumed; cannot hide a later change.
    assert_eq!(a.revision(), revision + 2);

    let (mut a, peer) = fixture(7);
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    a.decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    let revision = a.revision();
    a.collect(2).unwrap();
    a.observe_pose(740).unwrap(); // Missing the expected observation window.
    assert_eq!(a.revision(), revision + 1);
}
