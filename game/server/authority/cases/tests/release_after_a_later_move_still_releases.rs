#[test]
fn release_after_a_later_move_still_releases() {
    let (mut a, peer) = fixture(7);
    send(&mut a, peer, 2, 2, Action::Move(1)).unwrap();
    next_tick(&mut a);
    // The retransmitted Release still names the tick that has passed.
    send(&mut a, peer, 1, 2, Action::Release).unwrap();
    let settled = next_tick(&mut a);
    assert_eq!(settled.len(), 1);
    assert_eq!(settled[0].refusal, None);
    assert_eq!(a.owner(), None);
    assert_eq!(a.frontier(peer), Some(2));
    let old_epoch = InputIntent {
        epoch: a.identity(peer).unwrap().generation - 1,
        sequence: 3,
        target_tick: 4,
        action: Action::Take,
    };
    assert_eq!(a.enqueue(peer, old_epoch, true), Err(Refusal::Stale));
}
