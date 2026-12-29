#[test]
fn input_settlement_examples_match_independent_ticks() {
    // Ordinary in-memory game fixtures only; no packet, participant or guest execution.
    fn ready() -> (Authority, Entity) {
        let (mut a, peer) = fixture(7);
        for tick in 2..=99 {
            assert!(a.collect(tick).unwrap().is_empty());
        }
        (a, peer)
    }
    fn input(
        a: &Authority,
        peer: Entity,
        sequence: u64,
        target_tick: u64,
        action: Action,
    ) -> InputIntent {
        InputIntent {
            epoch: a.identity(peer).unwrap().generation,
            sequence,
            target_tick,
            action,
        }
    }
    fn queue(
        a: &mut Authority,
        peer: Entity,
        sequence: u64,
        target: u64,
        action: Action,
    ) -> Result<(), Refusal> {
        let value = input(a, peer, sequence, target, action);
        a.enqueue(peer, value, !matches!(action, Action::Move(_)))
    }
    fn step(
        a: &mut Authority,
        peer: Entity,
        tick: u64,
        keys: &[(u64, u64, Option<Refusal>)],
        direction: i32,
        label: &str,
    ) -> Vec<Settled> {
        let rows = a.collect(tick).unwrap();
        let observed: Vec<_> = rows
            .iter()
            .map(|r| (r.player, r.sequence, r.refusal))
            .collect();
        assert_eq!(observed, keys, "{label}: ordered settlements");
        assert!(
            rows.iter().all(|r| r.collected_tick == tick),
            "{label}: effective tick"
        );
        let player = a.identity(peer).unwrap().player;
        let steps = a.players[&player].steps;
        let x = a.position;
        let request = a.prepare(peer, 1, 1, 1, x, false).unwrap();
        let reply = expected(request.record);
        let commit = a
            .decide(&request, request.envelope, reply, tick, 1)
            .unwrap();
        assert_eq!(
            commit.direction, direction,
            "{label}: one selected motion plan"
        );
        assert_eq!(
            a.players[&player].steps,
            steps + 1,
            "{label}: one valid plan"
        );
        assert!(
            a.decide(&request, request.envelope, reply, tick, 1)
                .is_err(),
            "{label}: no duplicate plan"
        );
        assert_eq!(
            a.players[&player].steps,
            steps + 1,
            "{label}: unchanged after duplicate"
        );
        rows
    }
    {
        let (mut a, p) = ready();
        queue(&mut a, p, 1, 101, Action::Move(1)).unwrap();
        step(&mut a, p, 100, &[], 0, "one early/pending");
        assert_eq!(a.peers[&p].queue.len(), 1);
        assert_eq!(a.frontier(p), Some(0));
        let rows = step(&mut a, p, 101, &[(7, 1, None)], 1, "one early/due");
        assert_eq!(rows[0].original_tick, 101);
        step(&mut a, p, 102, &[], 0, "one early/neutral");
    }
    {
        let (mut a, p) = ready();
        queue(&mut a, p, 1, 100, Action::Move(1)).unwrap();
        step(&mut a, p, 100, &[(7, 1, None)], 1, "on time/lower edge");
        queue(&mut a, p, 2, 101, Action::Move(1)).unwrap();
        step(&mut a, p, 101, &[(7, 2, None)], 1, "on time/next key");
        step(&mut a, p, 102, &[], 0, "on time/neutral");
    }
    {
        let (mut a, p) = ready();
        step(&mut a, p, 100, &[], 0, "late held/original tick");
        assert_eq!(
            queue(&mut a, p, 1, 100, Action::Move(1)),
            Err(Refusal::Late)
        );
        step(&mut a, p, 101, &[], 0, "late held/no catch-up");
        assert_eq!(a.frontier(p), Some(0));
    }
    {
        let (mut a, p) = ready();
        queue(&mut a, p, 1, 115, Action::Move(1)).unwrap();
        assert_eq!(
            queue(&mut a, p, 2, 116, Action::Move(-1)),
            Err(Refusal::Window)
        );
        for tick in 100..115 {
            step(&mut a, p, tick, &[], 0, "W16/pending upper edge");
        }
        step(&mut a, p, 115, &[(7, 1, None)], 1, "W16/exact upper edge");
        step(&mut a, p, 116, &[], 0, "W16/refused outside key");
    }
    {
        let (mut a, p) = ready();
        step(&mut a, p, 100, &[], 0, "late one-shot/original tick");
        assert_eq!(a.owner(), Some(7));
        queue(&mut a, p, 1, 100, Action::Release).unwrap();
        let rows = step(&mut a, p, 101, &[(7, 1, None)], 0, "late one-shot/release");
        assert_eq!((rows[0].original_tick, rows[0].collected_tick), (100, 101));
        assert_eq!(a.owner(), None);
        step(&mut a, p, 102, &[], 0, "late one-shot/once");
    }
    {
        let (mut a, p) = ready();
        step(&mut a, p, 100, &[], 0, "expired one-shot/original tick");
        let old = input(&a, p, 1, 100, Action::Release);
        a.enqueue(p, old, true).unwrap();
        a.disconnect(p);
        assert_eq!(a.owner(), None);
        assert!(
            a.collect(101).unwrap().is_empty(),
            "expired stream drops its queued key without an outcome"
        );
        let new = a.admit(p, 11, &auth(7, 11)).unwrap();
        assert_ne!(new.generation, old.epoch);
        assert_eq!(a.enqueue(p, old, true), Err(Refusal::Stale));
        assert!(a.collect(102).unwrap().is_empty());
        // No control/target generation exists in InputIntent: those variants stay unavailable.
    }
    {
        let (mut a, p) = ready();
        // Omit the lost first arrival; do not simulate a transport.
        step(&mut a, p, 100, &[], 0, "recovered loss/missing");
        queue(&mut a, p, 1, 101, Action::Move(1)).unwrap();
        queue(&mut a, p, 1, 101, Action::Move(1)).unwrap();
        assert_eq!(a.peers[&p].queue.len(), 1);
        step(
            &mut a,
            p,
            101,
            &[(7, 1, None)],
            1,
            "recovered loss/one plan",
        );
        step(&mut a, p, 102, &[], 0, "recovered loss/neutral");
    }
    {
        let (mut a, p) = ready();
        queue(&mut a, p, 1, 100, Action::Move(1)).unwrap();
        step(&mut a, p, 100, &[(7, 1, None)], 1, "lost run/first");
        step(&mut a, p, 101, &[], 0, "lost run/missing 2");
        step(&mut a, p, 102, &[], 0, "lost run/missing 3");
        queue(&mut a, p, 4, 103, Action::Move(-1)).unwrap();
        step(&mut a, p, 103, &[(7, 4, None)], -1, "lost run/fresh 4");
        assert_eq!(a.frontier(p), Some(4)); // Maximum settled; no invented outcomes for 2 or 3.
    }
    {
        let (mut a, p) = ready();
        let original = input(&a, p, 1, 100, Action::Move(1));
        a.enqueue(p, original, false).unwrap();
        a.enqueue(p, original, false).unwrap();
        assert_eq!(
            queue(&mut a, p, 1, 100, Action::Move(-1)),
            Err(Refusal::ChangedDuplicate)
        );
        assert_eq!(a.peers[&p].queue.len(), 1);
        step(
            &mut a,
            p,
            100,
            &[(7, 1, None)],
            1,
            "duplicate/original wins",
        );
        assert_eq!(a.enqueue(p, original, false), Ok(()));
        assert!(a.peers[&p].queue.is_empty());
        step(
            &mut a,
            p,
            101,
            &[],
            0,
            "duplicate/settled retry has no new outcome",
        );
        // Current API does not return/replay the original settled outcome. SH4's clause stays open.
    }
    for reverse in [false, true] {
        let (mut a, p) = ready();
        let keys = if reverse {
            [(2, -1), (1, 1)]
        } else {
            [(1, 1), (2, -1)]
        };
        for (sequence, direction) in keys {
            queue(&mut a, p, sequence, 100, Action::Move(direction)).unwrap();
        }
        step(
            &mut a,
            p,
            100,
            &[(7, 1, None), (7, 2, None)],
            -1,
            "same target/higher sequence",
        );
        assert_eq!(a.frontier(p), Some(2));
        step(&mut a, p, 101, &[], 0, "same target/neutral");
        // Both current Settled rows have no refusal; do not invent a superseded status.
    }
    for swap_entities in [false, true] {
        for reverse_arrival in [false, true] {
            let mut world = World::new();
            let first = world.spawn_empty().id();
            let second = world.spawn_empty().id();
            let (p, other) = if swap_entities {
                (second, first)
            } else {
                (first, second)
            };
            let mut a = Authority::new(SessionPolicy(7));
            a.admit(p, 9, &auth(7, 9)).unwrap();
            a.admit(other, 10, &auth(8, 10)).unwrap();
            for tick in 1..=99 {
                assert!(a.collect(tick).unwrap().is_empty());
            }
            let order = if reverse_arrival {
                [other, p]
            } else {
                [p, other]
            };
            for peer in order {
                queue(&mut a, peer, 1, 100, Action::Take).unwrap();
            }
            step(
                &mut a,
                p,
                100,
                &[(7, 1, None), (8, 1, Some(Refusal::NotOwner))],
                0,
                "contention/stable player order",
            );
            assert_eq!(a.owner(), Some(7));
            queue(&mut a, p, 2, 101, Action::Move(1)).unwrap();
            step(
                &mut a,
                p,
                101,
                &[(7, 2, None)],
                1,
                "contention/winner moves",
            );
            // One pending game API cannot represent reordered concurrent worker completions.
        }
    }
    {
        let (mut a, p) = ready();
        queue(&mut a, p, 1, 100, Action::Move(1)).unwrap();
        queue(&mut a, p, 2, 101, Action::Move(-1)).unwrap();
        a.disconnect(p);
        assert!(a.collect(100).unwrap().is_empty());
        assert!(a.collect(101).unwrap().is_empty());
        assert_eq!(a.owner(), None);
        assert_eq!(a.identity(p), None);
    }
    {
        let (mut a, p) = ready();
        queue(&mut a, p, 1, 100, Action::Move(1)).unwrap();
        queue(&mut a, p, 2, 101, Action::Move(-1)).unwrap();
        a.set_policy(SessionPolicy(0)).unwrap();
        step(
            &mut a,
            p,
            100,
            &[(7, 1, Some(Refusal::Denied))],
            0,
            "revoked queued/first",
        );
        step(
            &mut a,
            p,
            101,
            &[(7, 2, Some(Refusal::Denied))],
            0,
            "revoked queued/second",
        );
        assert_eq!(a.owner(), Some(7)); // Current revocation denies movement, not owner identity.
    }
    {
        let (mut a, p) = ready();
        assert_eq!(QUEUE, 64);
        for sequence in 1..=64 {
            queue(&mut a, p, sequence, 100, Action::Move(1)).unwrap();
        }
        assert_eq!(a.peers[&p].queue.len(), 64);
        assert_eq!(
            queue(&mut a, p, 65, 100, Action::Move(-1)),
            Err(Refusal::Limit)
        );
        assert_eq!(a.peers[&p].queue.len(), 64);
        let keys: Vec<_> = (1..=64).map(|sequence| (7, sequence, None)).collect();
        step(&mut a, p, 100, &keys, 1, "Q64/retained keys and one plan");
        assert_eq!(a.frontier(p), Some(64));
        step(&mut a, p, 101, &[], 0, "Q64/no excess effect");
    }
}
