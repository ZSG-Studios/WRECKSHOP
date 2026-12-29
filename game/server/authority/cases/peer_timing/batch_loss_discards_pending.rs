#[test]
fn batch_loss_discards_pending() {
    let mut cache = cache();
    cache.event(&event(), id(), 12.0);
    cache.begin_batch(false);
    assert!(cache.take(Entity::PLACEHOLDER, id()).is_none());
}
