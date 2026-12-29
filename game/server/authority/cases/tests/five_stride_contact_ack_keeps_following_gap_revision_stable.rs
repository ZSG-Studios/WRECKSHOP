#[test]
fn five_stride_contact_ack_keeps_following_gap_revision_stable() {
    let mut a = Authority::new(SessionPolicy(7));
    let peer = Entity::PLACEHOLDER;
    a.admit(peer, 9, &auth(7, 9)).unwrap();
    a.owner = Some(7);
    a.observe_pose(-100).unwrap();
    let baseline = a.revision();
    let positions = [-90, -80, -70, -60, -50];
    let mut x = -100;
    for (index, next_x) in positions.into_iter().enumerate() {
        let tick = index as u64 + 1;
        a.observe_pose(x).unwrap();
        a.enqueue(
            peer,
            InputIntent {
                epoch: 1,
                sequence: tick,
                target_tick: tick,
                action: Action::Move(1),
            },
            false,
        )
        .unwrap();
        a.collect(tick).unwrap();
        // NET24: physical begin on the fourth stride; the queued contact is
        // first acknowledged by the fifth ordinary exchange, not repeatedly.
        let contact = tick == 5;
        let request = a.prepare(peer, 1, 1, 1, x, contact).unwrap();
        let commit = a
            .decide(
                &request,
                request.envelope,
                expected(request.record),
                tick,
                1,
            )
            .unwrap();
        assert_eq!(commit.next_x_mm, next_x);
        assert_eq!(commit.contact_ack, contact);
        assert_eq!(a.revision(), baseline + tick);
        x = next_x;
    }
    let final_moving_revision = a.revision();
    a.observe_pose(-50).unwrap();
    assert_eq!(a.revision(), final_moving_revision);
    a.collect(6).unwrap();
    let request = a.prepare(peer, 1, 1, 1, -50, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 6, 1)
        .unwrap();
    assert_eq!(commit.direction, 0);
    assert!(!commit.contact_ack);
    assert_eq!(a.players[&7].hits, 1);
    assert_eq!(a.revision(), final_moving_revision);
}
