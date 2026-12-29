#[test]
fn wrong_old_generation_is_refused() {
    let mut cache = cache();
    cache.event(&event(), id(), 12.0);
    let mut other = id();
    other.generation = 2;
    assert!(cache.take(Entity::PLACEHOLDER, other).is_none());
}
