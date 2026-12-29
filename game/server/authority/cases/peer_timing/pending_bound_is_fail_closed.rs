#[test]
fn pending_bound_is_fail_closed() {
    let mut cache = cache();
    let mut world = World::new();
    for _ in 0..=super::super::MAX_PEERS {
        let peer = world.spawn_empty().id();
        let mut value = sample();
        value.entity = peer;
        cache.event(
            &TimeoutObserved {
                entity: peer,
                timing: Some(value),
            },
            id(),
            12.0,
        );
    }
    assert!(cache.unavailable);
    assert!(cache.pending.is_empty());
}
