#[test]
fn refused_admission_disconnects_only_that_link() {
    let mut host = Host::new();
    let first = host.link(7, 9);
    host.collect();
    // The same attempt identity cannot be admitted twice.
    let reused = host.link(7, 9);
    host.collect();
    assert_eq!(host.dropped(), [reused]);
    assert!(host.world.get::<ProtocolApproval>(reused).is_none());
    assert!(host.epoch(first).is_some());
}
