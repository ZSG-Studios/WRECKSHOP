#[test]
fn replaced_connection_is_disconnected() {
    let mut host = Host::new();
    let other = host.link(8, 9);
    let old = host.link(7, 10);
    host.collect();
    assert!(host.dropped().is_empty());
    let old_epoch = host.epoch(old).expect("current connection admitted");
    let other_epoch = host.epoch(other).expect("distinct player admitted");
    host.world.resource_mut::<Authority>().owner = Some(7);
    // The ordinary admission path refuses a repeated attempt for this player.
    let refused = host.link(7, 10);
    host.collect();
    assert_eq!(host.dropped(), [refused]);
    assert!(host.epoch(refused).is_none());
    assert_eq!(host.epoch(old), Some(old_epoch));
    assert_eq!(host.epoch(other), Some(other_epoch));
    assert!(host.world.get::<Audience>(old).is_some());
    assert_eq!(host.world.resource::<Authority>().owner(), Some(7));

    let new = host.link(7, 11);
    host.collect();
    assert_eq!(host.dropped(), [refused, old]);
    assert!(host.epoch(old).is_none());
    let new_epoch = host.epoch(new).expect("replacement connection admitted");
    assert_ne!(new_epoch, old_epoch);
    assert_eq!(host.epoch(other), Some(other_epoch));
    assert!(host.world.get::<Audience>(old).is_none());
    assert!(host.world.get::<Audience>(new).is_some());
    assert_eq!(host.world.resource::<Authority>().owner(), None);

    // Complete the synthetic old-link teardown in a later Collect.
    host.world.despawn(old);
    host.collect();
    assert_eq!(host.dropped(), [refused, old]);
    assert_eq!(host.epoch(new), Some(new_epoch));
    assert_eq!(host.epoch(other), Some(other_epoch));
    assert!(host.world.get::<Audience>(new).is_some());
    assert!(host.world.get::<Audience>(other).is_some());
    assert_eq!(host.world.resource::<Authority>().owner(), None);

    let facts = host.world.resource::<Messages<AuthorityFact>>();
    let retired: Vec<_> = facts
        .get_cursor()
        .read(facts)
        .filter_map(|fact| match fact {
            AuthorityFact::PeerRetiredObserved { retirement, .. } => {
                Some((retirement.peer, retirement.epoch, retirement.reason))
            }
            _ => None,
        })
        .collect();
    assert_eq!(retired, [(old, old_epoch, PeerRetirementReason::Replacement)]);
}
