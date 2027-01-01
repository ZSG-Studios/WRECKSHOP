#[test]
fn settled_sequence_is_not_reused_by_the_other_action_type() {
    let (mut a, peer) = fixture(7);
    send(&mut a, peer, 1, 2, Action::Move(1)).unwrap();
    next_tick(&mut a);
    // Sequence 2 stays unused. 128 later Moves evict sequence 1.
    settle_moves(&mut a, peer, 3..=130);
    let target = a.tick + 1;
    assert_eq!(
        send(&mut a, peer, 1, target, Action::Release),
        Err(Refusal::Stale)
    );
    send(&mut a, peer, 2, target, Action::Release).unwrap();
    assert_eq!(next_tick(&mut a)[0].refusal, None);
    // The action's sequence is spent for Moves too, also once evicted.
    settle_moves(&mut a, peer, 131..=260);
    let target = a.tick + 1;
    assert_eq!(
        send(&mut a, peer, 2, target, Action::Move(1)),
        Err(Refusal::Stale)
    );
    // An action further behind than the tracked sequences is refused.
    settle_moves(&mut a, peer, 2000..=2000);
    let target = a.tick + 1;
    assert_eq!(
        send(&mut a, peer, 500, target, Action::Take),
        Err(Refusal::Stale)
    );
}
