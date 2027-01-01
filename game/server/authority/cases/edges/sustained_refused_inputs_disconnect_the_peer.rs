#[test]
fn sustained_refused_inputs_disconnect_the_peer() {
    let mut host = Host::new();
    let honest = host.link(7, 9);
    let flooder = host.link(8, 10);
    host.collect();
    let (honest_epoch, flood_epoch) = (host.epoch(honest).unwrap(), host.epoch(flooder).unwrap());
    // Below the one-tick bound every time, and far above the sustained rate.
    for _ in 0..5 {
        host.offer(flooder, flood_epoch + 100, 1_000);
        host.collect();
    }
    assert!(host.dropped().is_empty());
    host.offer(flooder, flood_epoch + 100, 1_000);
    host.collect();
    assert_eq!(host.dropped(), [flooder]);
    // Refusal messages stop at their cap while the peer is still connected:
    // the first tick fits, and the second adds only what drained meanwhile.
    assert_eq!(host.outcomes(flooder), PEER_OUTCOMES + PEER_DECAY);
    // Refusals at the allowed rate never build up.
    for _ in 0..PEER_OUTCOMES {
        host.offer(honest, honest_epoch + 100, PEER_DECAY);
        host.collect();
    }
    assert_eq!(host.dropped(), [flooder]);
    assert_eq!(host.outcomes(honest), PEER_OUTCOMES * PEER_DECAY);
}
