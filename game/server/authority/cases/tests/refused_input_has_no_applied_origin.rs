#[test]
fn refused_input_has_no_applied_origin() {
    let (mut a, peer) = fixture(0);
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    let source = raw_collect(&a, peer, input, 15);
    a.enqueue_observed(peer, input, false, Some(source))
        .unwrap();
    let settled = a.collect(2).unwrap();
    assert_eq!(settled[0].refusal, Some(Refusal::Denied));
    let commit = complete_provenance_move(&mut a, peer);
    assert_eq!(commit.direction, 0);
    assert!(a.take_applied_motion_source(&commit).is_none());
    assert!(a.drain_applied_takes().is_empty());
}
