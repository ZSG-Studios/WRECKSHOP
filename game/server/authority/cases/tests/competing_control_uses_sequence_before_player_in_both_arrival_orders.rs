#[test]
fn competing_control_uses_sequence_before_player_in_both_arrival_orders() {
    for reverse_arrival in [false, true] {
        for swap_players in [false, true] {
            let mut world = World::new();
            let first = world.spawn_empty().id();
            let second = world.spawn_empty().id();
            let mut a = Authority::new(SessionPolicy(7));
            a.admit(first, 9, &auth(7, 9)).unwrap();
            a.admit(second, 10, &auth(8, 10)).unwrap();
            let (winner, loser, winning_player) = if swap_players {
                (first, second, 7)
            } else {
                (second, first, 8)
            };
            let requests = [(winner, 24), (loser, 26)];
            let order = if reverse_arrival { [1, 0] } else { [0, 1] };
            for index in order {
                let (peer, sequence) = requests[index];
                a.enqueue(
                    peer,
                    InputIntent {
                        epoch: a.identity(peer).unwrap().generation,
                        sequence,
                        target_tick: 1,
                        action: Action::Take,
                    },
                    true,
                )
                .unwrap();
            }
            let settled = a.collect(1).unwrap();
            assert_eq!(a.owner(), Some(winning_player));
            assert_eq!(settled.len(), 2);
            assert_eq!(
                (settled[0].peer, settled[0].sequence, settled[0].refusal),
                (winner, 24, None)
            );
            assert_eq!(
                (settled[1].peer, settled[1].sequence, settled[1].refusal),
                (loser, 26, Some(Refusal::NotOwner))
            );
        }
    }
}
