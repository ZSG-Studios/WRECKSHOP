#[test]
fn only_a_received_disconnect_retires_clean() {
    use lightyear::netcode::server_plugin::{ConnectionTiming, TimeoutObserved};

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
    let timed_out = host.link(11, 15);
    host.collect();

    left(&mut host, clean, 10);
    host.world.despawn(clean);
    host.world.despawn(silent);

    // A valid native timeout takes precedence even if a leave is also cached.
    let id = host.world.resource::<Authority>().identity(timed_out).unwrap();
    left(&mut host, timed_out, 15);
    host.world
        .resource_mut::<super::super::peer_timing::PeerTiming>()
        .observe_timeout_for_test(
            &TimeoutObserved {
                entity: timed_out,
                timing: Some(ConnectionTiming {
                    entity: timed_out,
                    now_seconds: 12.0,
                    last_receive_seconds: 1.0,
                    timeout_seconds: 10,
                    deadline_seconds: 11.0,
                }),
            },
            id,
            12.0,
        );
    host.world.despawn(timed_out);
    // A record never outranks the Host's own replacement or session close.
    left(&mut host, replaced, 12);
    host.link(9, 14);
    host.collect();
    left(&mut host, closing, 13);
    host.world.run_system_once(retire).unwrap();

    let messages = host.world.resource::<Messages<AuthorityFact>>();
    let mut cursor = messages.get_cursor();
    let mut retirements: Vec<_> = cursor
        .read(messages)
        .filter_map(|fact| match fact {
            AuthorityFact::PeerRetiredObserved { retirement, .. } => {
                Some(retirement)
            }
            _ => None,
        })
        .collect();
    // Stable: player 9 keeps replacement first, then its new link at close.
    retirements.sort_by_key(|row| row.player);
    let timeout = retirements.iter().find(|row| row.player == 11).unwrap();
    assert_eq!(timeout.peer, timed_out);
    assert_eq!(timeout.epoch, id.generation);
    assert_eq!(timeout.timeout_seconds, 10);
    assert_eq!(timeout.idle_milliseconds, Some(11000));
    assert_eq!(
        retirements
            .into_iter()
            .map(|row| (row.player, row.reason))
            .collect::<Vec<_>>(),
        [
            (7, PeerRetirementReason::Clean),
            (8, PeerRetirementReason::Unknown),
            (9, PeerRetirementReason::Replacement),
            (9, PeerRetirementReason::Unknown),
            (10, PeerRetirementReason::Unknown),
            (11, PeerRetirementReason::Timeout),
        ]
    );
}
