#[test]
fn neutral_worker_exchange_preserves_revision_but_advances_validated_counters() {
    let (mut a, peer) = fixture(7);
    a.collect(2).unwrap();
    let revision = a.revision();
    let steps = a.players[&7].steps;
    let hits = a.players[&7].hits;
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 2, 1)
        .unwrap();
    assert_eq!(commit.direction, 0);
    assert_eq!(commit.next_x_mm, 750);
    assert_eq!(commit.revision, revision);
    assert_eq!(a.revision(), revision);
    assert_eq!(a.players[&7].steps, steps + 1);
    assert_eq!(a.players[&7].hits, hits);
    assert!(
        a.decide(&request, request.envelope, expected(request.record), 2, 1)
            .is_err()
    );

    a.enqueue(
        peer,
        InputIntent {
            epoch: 1,
            sequence: 1,
            target_tick: 3,
            action: Action::Move(1),
        },
        false,
    )
    .unwrap();
    a.collect(3).unwrap();
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 3, 1)
        .unwrap();
    assert_eq!(commit.direction, 1);
    assert_eq!(a.revision(), revision + 1);

    a.collect(4).unwrap();
    let request = a.prepare(peer, 1, 1, 1, 750, true).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 4, 1)
        .unwrap();
    assert_eq!(commit.direction, 0);
    assert!(commit.contact_ack);
    assert_eq!(a.revision(), revision + 2);
    assert_eq!(a.players[&7].hits, hits + 1);
}
