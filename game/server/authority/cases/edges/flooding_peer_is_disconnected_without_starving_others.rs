#[test]
fn flooding_peer_is_disconnected_without_starving_others() {
    let mut host = Host::new();
    let flooder = host.link(7, 9);
    let honest = host.link(8, 10);
    host.collect();
    let (flood_epoch, honest_epoch) = (host.epoch(flooder).unwrap(), host.epoch(honest).unwrap());
    // One more than any stalled connection can deliver.
    host.offer(flooder, flood_epoch, PEER_BURST + 1);
    host.offer(honest, honest_epoch, 1);
    host.collect();
    assert_eq!(host.dropped(), [flooder]);
    assert_eq!(host.epoch(flooder), None);
    assert_eq!(host.world.resource::<Authority>().peers[&honest].queue.len(), 1);
}
