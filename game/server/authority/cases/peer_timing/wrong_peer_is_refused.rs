#[test]
fn wrong_peer_is_refused() {
    let mut cache = cache();
    let mut event = event();
    event.timing.as_mut().unwrap().entity = World::new().spawn_empty().id();
    cache.event(&event, id(), 12.0);
    assert!(cache.take(Entity::PLACEHOLDER, id()).is_none());
}
