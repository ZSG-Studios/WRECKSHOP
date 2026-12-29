#[test]
fn duplicate_offer_keeps_original_collect_origin() {
    let (mut a, peer) = fixture(7);
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    let first = raw_collect(&a, peer, input, 13);
    let later = raw_collect(&a, peer, input, 14);
    a.enqueue_observed(peer, input, false, Some(first)).unwrap();
    a.enqueue_observed(peer, input, false, Some(later)).unwrap();
    a.collect(2).unwrap();
    let commit = complete_provenance_move(&mut a, peer);
    assert_eq!(a.take_applied_motion_source(&commit), Some(first));
}
