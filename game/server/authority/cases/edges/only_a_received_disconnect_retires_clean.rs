#[test]
fn only_a_received_disconnect_retires_clean() {
    fn left(host: &mut Host, peer: Entity, attempt: u64) {
        let id = host.world.resource::<Authority>().identity(peer).unwrap();
        host.world
            .resource_mut::<super::super::peer_timing::PeerTiming>()
            .leave(peer, attempt, id);
    }

    let mut host = Host::new();
    let clean = host.link(7, 10);
    let silent = host.link(8, 11);
    let replaced = host.link(9, 12);
    let closing = host.link(10, 13);
    host.collect();

    left(&mut host, clean, 10);
    host.world.despawn(clean);
    host.world.despawn(silent);
    // A record never outranks the Host's own replacement or session close.
    left(&mut host, replaced, 12);
    host.link(9, 14);
    host.collect();
    left(&mut host, closing, 13);
    host.world.run_system_once(retire).unwrap();

    let messages = host.world.resource::<Messages<AuthorityFact>>();
    let mut reasons: Vec<_> = messages
        .get_cursor()
        .read(messages)
        .filter_map(|fact| match fact {
            AuthorityFact::PeerRetiredObserved { retirement, .. } => {
                Some((retirement.player, retirement.reason))
            }
            _ => None,
        })
        .collect();
    // Stable: player 9 keeps replacement first, then its new link at close.
    reasons.sort_by_key(|(player, _)| *player);
    assert_eq!(
        reasons,
        [
            (7, PeerRetirementReason::Clean),
            (8, PeerRetirementReason::Unknown),
            (9, PeerRetirementReason::Replacement),
            (9, PeerRetirementReason::Unknown),
            (10, PeerRetirementReason::Unknown),
        ]
    );
}
