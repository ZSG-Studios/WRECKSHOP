#[test]
fn replacement_motion_keeps_new_raw_actor() {
    let (mut a, old) = fixture(7);
    let mut world = World::new();
    let fresh = world.spawn_empty().id();
    let id = a.admit(fresh, 10, &auth(7, 10)).unwrap();
    let stale = InputIntent {
        epoch: 1,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    assert_eq!(a.enqueue(old, stale, false), Err(Refusal::Authentication));
    let take = InputIntent {
        epoch: id.generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Take,
    };
    let motion = InputIntent {
        epoch: id.generation,
        sequence: 2,
        target_tick: 2,
        action: Action::Move(1),
    };
    let take_source = raw_collect(&a, fresh, take, 16);
    let move_source = raw_collect(&a, fresh, motion, 17);
    a.enqueue_observed(fresh, take, true, Some(take_source))
        .unwrap();
    a.enqueue_observed(fresh, motion, false, Some(move_source))
        .unwrap();
    a.collect(2).unwrap();
    let commit = complete_provenance_move(&mut a, fresh);
    assert_eq!(a.take_applied_motion_source(&commit), Some(move_source));
    assert_ne!(move_source.peer, old);
    assert_eq!(move_source.epoch, id.generation);
    assert_eq!(a.drain_applied_takes()[0].source, take_source);
}
