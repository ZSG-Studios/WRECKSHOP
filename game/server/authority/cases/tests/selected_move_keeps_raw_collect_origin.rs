#[test]
fn selected_move_keeps_raw_collect_origin() {
    let (mut a, peer) = fixture(7);
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    let source = raw_collect(&a, peer, input, 11);
    a.enqueue_observed(peer, input, false, Some(source))
        .unwrap();
    a.collect(2).unwrap();
    let commit = complete_provenance_move(&mut a, peer);
    assert_eq!(a.take_applied_motion_source(&commit), Some(source));
    assert_eq!(a.take_applied_motion_source(&commit), None);
}
