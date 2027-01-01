#[test]
fn closed_links_free_their_attempt_slots() {
    let mut host = Host::new();
    // As many links as the bound allows have come and gone.
    for _ in 0..ATTEMPTS {
        let gone = host.world.spawn_empty().id();
        host.world.despawn(gone);
        host.world.resource_mut::<Edges>().attempted.insert(gone);
    }
    let next = host.link(7, 9);
    host.collect();
    assert!(host.epoch(next).is_some());
    assert!(matches!(
        host.world.resource::<NextState<SessionState>>(),
        NextState::Unchanged
    ));
    // A link that is still there keeps its slot.
    assert_eq!(
        host.world.resource::<Edges>().attempted,
        HashSet::from([next])
    );
}
