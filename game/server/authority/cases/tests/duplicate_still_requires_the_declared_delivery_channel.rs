#[test]
fn duplicate_still_requires_the_declared_delivery_channel() {
    let (mut authority, peer) = fixture(7);
    let input = InputIntent {
        epoch: 1,
        sequence: 9,
        target_tick: 2,
        action: Action::Move(1),
    };
    assert!(authority.enqueue(peer, input, false).is_ok());
    assert_eq!(authority.enqueue(peer, input, true), Err(Refusal::Delivery));
    assert_eq!(authority.peers[&peer].queue.len(), 1);
}
