#[test]
fn timeout_is_consumed_once() {
    let mut cache = cache();
    cache.event(&event(), id(), 12.0);
    let proof = cache.take(Entity::PLACEHOLDER, id()).unwrap();
    assert_eq!(proof.timeout_seconds, 10);
    assert_eq!(proof.idle_milliseconds, Some(11000));
    assert!(cache.take(Entity::PLACEHOLDER, id()).is_none());
}
