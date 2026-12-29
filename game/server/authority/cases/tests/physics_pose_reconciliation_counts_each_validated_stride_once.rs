#[test]
fn physics_pose_reconciliation_counts_each_validated_stride_once() {
    let (mut a, peer) = fixture(7);
    let before = a.revision();
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    assert_eq!(commit.next_x_mm, 740);
    assert_eq!(a.position, 750); // Never publish a predicted pose as a physics sample.
    assert_eq!(a.revision(), before + 1);
    a.observe_pose(740).unwrap(); // Actual prior completed sample at the next Collect.
    assert_eq!(a.position, 740);
    assert_eq!(a.revision(), before + 1);
    assert!(a.motion_pose.is_none());
    a.collect(2).unwrap();
    let request = a.prepare(peer, 1, 1, 1, 740, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 2, 1)
        .unwrap();
    assert_eq!(commit.direction, 0);
    assert_eq!(a.revision(), before + 1);
    a.observe_pose(740).unwrap();
    assert_eq!(a.revision(), before + 1);
}
