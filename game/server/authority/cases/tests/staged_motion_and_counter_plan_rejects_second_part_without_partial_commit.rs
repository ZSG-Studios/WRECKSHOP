#[test]
fn staged_motion_and_counter_plan_rejects_second_part_without_partial_commit() {
    let (mut authority, peer) = fixture(7);
    let prepared = authority.prepare(peer, 9, 1, 9, 750, true).unwrap();
    let mut bad = expected(prepared.record);
    bad[8] = bad[8].wrapping_add(1);
    let before = authority.players[&7];
    let revision = authority.revision;
    assert_eq!(
        authority
            .decide(&prepared, prepared.envelope, bad, 1, 9)
            .unwrap_err(),
        Refusal::Reply
    );
    assert_eq!(authority.players[&7].steps, before.steps);
    assert_eq!(authority.players[&7].hits, before.hits);
    assert_eq!(authority.position, 750);
    assert_eq!(authority.revision, revision);
    authority
        .enqueue(
            peer,
            InputIntent {
                epoch: 1,
                sequence: 99,
                target_tick: 2,
                action: Action::Move(1),
            },
            false,
        )
        .unwrap();
    authority.collect(2).unwrap();
    let valid = authority.prepare(peer, 9, 1, 9, 750, false).unwrap();
    let reply = expected(valid.record);
    let commit = authority
        .decide(&valid, valid.envelope, reply, 2, 9)
        .unwrap();
    assert_eq!(commit.direction, 1);
    assert_eq!(authority.players[&7].steps, before.steps + 1);
    assert!(
        authority
            .decide(&valid, valid.envelope, reply, 2, 9)
            .is_err()
    );
    assert_eq!(authority.players[&7].steps, before.steps + 1);
}
