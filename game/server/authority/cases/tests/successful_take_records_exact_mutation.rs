#[test]
fn successful_take_records_exact_mutation() {
    let (mut a, peer) = fixture(7);
    a.owner = None;
    let before = a.revision();
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Take,
    };
    let source = raw_collect(&a, peer, input, 12);
    a.enqueue_observed(peer, input, true, Some(source)).unwrap();
    a.collect(2).unwrap();
    let applied = a.drain_applied_takes();
    assert_eq!(applied.len(), 1);
    assert_eq!(applied[0].source, source);
    assert_eq!(applied[0].before_owner, None);
    assert_eq!(applied[0].after_owner, Some(7));
    assert_eq!(applied[0].before_revision, before);
    assert_eq!(applied[0].after_revision, before + 1);
    assert!(a.drain_applied_takes().is_empty());
}
