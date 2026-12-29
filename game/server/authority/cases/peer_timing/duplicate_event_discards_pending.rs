#[test]
fn duplicate_event_discards_pending() {
    let mut cache = cache();
    cache.event(&event(), id(), 12.0);
    cache.event(&event(), id(), 12.0);
    assert!(cache.unavailable);
    assert!(cache.pending.is_empty());
}
