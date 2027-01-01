#[test]
fn stalled_peer_delivery_keeps_the_connection() {
    // Nine inputs a tick for three seconds, and for one tick less than the
    // ten second connection timeout.
    for stalled in [3 * 60 * 9, (10 * 60 - 1) * 9] {
        for parts in [1, 2] {
            // A refused backlog costs the same allowance as an accepted one.
            for stale in [0, 100] {
                let mut host = Host::new();
                let peer = host.link(7, 9);
                host.collect();
                let epoch = host.epoch(peer).unwrap();
                for part in 0..parts {
                    let count = stalled / parts + if part == 0 { stalled % parts } else { 0 };
                    host.offer(peer, epoch + stale, count);
                    host.collect();
                }
                // The client goes on at its normal rate while the backlog drains.
                for _ in 0..60 {
                    host.offer(peer, epoch + stale, 9);
                    host.collect();
                }
                assert!(host.dropped().is_empty(), "{stalled} in {parts}, stale {stale}");
                assert!(host.epoch(peer).is_some());
            }
        }
    }
}
