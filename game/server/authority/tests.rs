use super::*;
fn auth(player: u64, attempt: u64) -> [u8; USER_DATA_BYTES] {
    let mut data = [0; USER_DATA_BYTES];
    data[..8].copy_from_slice(b"WRECKS01");
    data[8..16].copy_from_slice(&player.to_le_bytes());
    data[16..24].copy_from_slice(&attempt.to_le_bytes());
    data
}
fn fixture(mask: u32) -> (Authority, Entity) {
    let mut a = Authority::new(SessionPolicy(mask));
    let peer = Entity::PLACEHOLDER;
    a.admit(peer, 9, &auth(7, 9)).unwrap();
    a.collect(1).unwrap();
    a.observe_pose(750).unwrap();
    a.owner = Some(7);
    a.intents.insert(7, -1);
    a.players.get_mut(&7).unwrap().steps = 4;
    a.players.get_mut(&7).unwrap().hits = 1;
    (a, peer)
}
fn expected(r: Record) -> Record {
    [
        48,
        2,
        r[2],
        r[3],
        r[4],
        r[5],
        r[7],
        r[6],
        r[9] + 1,
        r[10] + r[8],
        r[8],
        0,
    ]
}
#[test]
fn all_eight_grants_mask_inputs_and_validate_replies() {
    for mask in 0..8 {
        let (mut a, p) = fixture(mask);
        let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
        assert_eq!(request.record[6], if mask & 2 != 0 { 750 } else { 0 });
        assert_eq!(request.record[7], if mask & 1 != 0 { u32::MAX } else { 0 });
        assert_eq!(request.record[8], u32::from(mask & 4 != 0));
        let result = a
            .decide(&request, request.envelope, expected(request.record), 1, 1)
            .unwrap();
        assert_eq!(result.steps, 5);
        assert_eq!(result.hits, 1 + u32::from(mask & 4 != 0));
    }
}
#[test]
fn mask_five_matches_independent_v9_wire_positions() {
    let (mut a, p) = fixture(5);
    let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
    let reply = [48, 2, 1, 1, 1, 5, u32::MAX, 0, 5, 2, 1, 0];
    let result = a.decide(&request, request.envelope, reply, 1, 1).unwrap();
    assert_eq!(result.next_x_mm, 740);
}
#[test]
fn every_bad_reply_word_is_atomic() {
    for word in 0..12 {
        let (mut a, p) = fixture(7);
        let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
        let mut reply = expected(request.record);
        reply[word] ^= 1;
        let before = (
            a.players[&7].steps,
            a.players[&7].hits,
            a.revision,
            a.position,
            a.owner,
        );
        assert_eq!(
            a.decide(&request, request.envelope, reply, 1, 1)
                .unwrap_err(),
            Refusal::Reply
        );
        assert_eq!(
            (
                a.players[&7].steps,
                a.players[&7].hits,
                a.revision,
                a.position,
                a.owner
            ),
            before
        );
    }
}
#[test]
fn duplicate_commit_and_second_prepare_do_not_repeat_movement() {
    let (mut a, p) = fixture(7);
    let request = a.prepare(p, 1, 1, 1, 750, false).unwrap();
    a.decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    assert!(
        a.decide(&request, request.envelope, expected(request.record), 1, 1)
            .is_err()
    );
    assert_eq!(
        a.prepare(p, 1, 1, 1, 750, false).unwrap_err(),
        Refusal::Busy
    );
}
#[test]
fn revocation_between_prepare_and_decide_discards_reply() {
    let (mut a, p) = fixture(7);
    let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
    a.set_policy(SessionPolicy(0)).unwrap();
    assert!(
        a.decide(&request, request.envelope, expected(request.record), 1, 1)
            .is_err()
    );
    assert_eq!(a.players[&7].steps, 4);
}
#[test]
fn late_reply_and_worker_restart_do_not_commit() {
    for (now, incarnation) in [(2, 1), (1, 2)] {
        let (mut a, p) = fixture(7);
        let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
        assert_eq!(
            a.decide(
                &request,
                request.envelope,
                expected(request.record),
                now,
                incarnation
            )
            .unwrap_err(),
            Refusal::Expired
        );
        assert_eq!(a.players[&7].steps, 4);
    }
}
#[test]
fn grants_missing_denied_unknown_refused_addition_waits_for_collect() {
    assert_eq!(SessionPolicy::parse("").unwrap().mask(), 0);
    assert!(SessionPolicy::parse("movemnt=true").is_err());
    let mut a = Authority::new(SessionPolicy(0));
    a.set_policy(SessionPolicy(7)).unwrap();
    assert_eq!(a.policy.mask(), 0);
    a.collect(1).unwrap();
    assert_eq!(a.policy.mask(), 7);
}
#[test]
fn input_window_delivery_and_changed_duplicates_refuse() {
    let (mut a, p) = fixture(7);
    let input = InputIntent {
        epoch: 1,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    assert_eq!(a.enqueue(p, input, true), Err(Refusal::Delivery));
    a.enqueue(p, input, false).unwrap();
    a.enqueue(p, input, false).unwrap();
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                action: Action::Move(-1),
                ..input
            },
            false
        ),
        Err(Refusal::ChangedDuplicate)
    );
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                sequence: 2,
                target_tick: 18,
                ..input
            },
            false
        ),
        Err(Refusal::Window)
    );
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                sequence: 2,
                target_tick: 1,
                ..input
            },
            false
        ),
        Err(Refusal::Late)
    );
}
#[test]
fn control_is_stable_order_and_missing_movement_is_neutral() {
    let mut a = Authority::new(SessionPolicy(7));
    let p = Entity::PLACEHOLDER;
    a.admit(p, 9, &auth(7, 9)).unwrap();
    a.enqueue(
        p,
        InputIntent {
            epoch: 1,
            sequence: 2,
            target_tick: 1,
            action: Action::Move(1),
        },
        false,
    )
    .unwrap();
    a.enqueue(
        p,
        InputIntent {
            epoch: 1,
            sequence: 1,
            target_tick: 1,
            action: Action::Take,
        },
        true,
    )
    .unwrap();
    a.collect(1).unwrap();
    assert_eq!(a.owner(), Some(7));
    assert_eq!(a.intents[&7], 1);
    a.collect(2).unwrap();
    let request = a.prepare(p, 1, 1, 1, 0, false).unwrap();
    assert_eq!(request.record[7], 0);
}
#[test]
fn bounded_queue_and_counter_overflow_fail_closed() {
    let (mut a, p) = fixture(7);
    for sequence in 1..=QUEUE as u64 {
        a.enqueue(
            p,
            InputIntent {
                epoch: 1,
                sequence,
                target_tick: 2,
                action: Action::Move(1),
            },
            false,
        )
        .unwrap();
    }
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                epoch: 1,
                sequence: 65,
                target_tick: 2,
                action: Action::Move(1)
            },
            false
        ),
        Err(Refusal::Limit)
    );
    a.players.get_mut(&7).unwrap().steps = u32::MAX;
    assert_eq!(
        a.prepare(p, 1, 1, 1, 750, false).unwrap_err(),
        Refusal::Overflow
    );
}
#[test]
fn disconnect_invalidates_pending_and_control() {
    let (mut a, p) = fixture(7);
    let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
    a.disconnect(p);
    assert_eq!(a.owner(), None);
    assert!(
        a.decide(&request, request.envelope, expected(request.record), 1, 1)
            .is_err()
    );
}

#[test]
fn package_request_is_a_ceiling_on_policy_restoration() {
    let mut a = Authority::from_policy(SessionPolicy(7), RequestedGrants::new(5).unwrap());
    assert_eq!(a.policy.mask(), 5);
    a.set_policy(SessionPolicy(0)).unwrap();
    assert_eq!(a.policy.mask(), 0);
    a.set_policy(SessionPolicy(7)).unwrap();
    assert_eq!(a.policy.mask(), 0);
    a.collect(1).unwrap();
    assert_eq!(a.policy.mask(), 5);
    assert!(RequestedGrants::new(8).is_err());
}
#[test]
fn wrong_reply_envelope_cannot_cancel_valid_pending_work() {
    let (mut a, p) = fixture(7);
    let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
    let wrong = Envelope {
        session: 2,
        ..request.envelope
    };
    assert_eq!(
        a.decide(&request, wrong, expected(request.record), 1, 1)
            .unwrap_err(),
        Refusal::Stale
    );
    a.decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
}
#[test]
fn rejoin_preserves_player_and_retires_old_input_epoch() {
    let (mut a, p) = fixture(7);
    let old = a.identity(p).unwrap();
    a.disconnect(p);
    let new = a.admit(p, 11, &auth(7, 11)).unwrap();
    assert_eq!(new.player, old.player);
    assert_ne!(new.generation, old.generation);
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                epoch: old.generation,
                sequence: 1,
                target_tick: 2,
                action: Action::Take
            },
            true
        ),
        Err(Refusal::Stale)
    );
}

#[test]
fn protocol_approval_requires_matching_nonzero_identity_and_schema() {
    let expected = [19; 32];
    assert_eq!(
        ProtocolApproval::compare(71, 1, expected, expected)
            .unwrap()
            .attempt,
        71
    );
    assert!(ProtocolApproval::compare(0, 1, expected, expected).is_err());
    assert!(ProtocolApproval::compare(71, 2, expected, expected).is_err());
    assert!(ProtocolApproval::compare(71, 1, [20; 32], expected).is_err());
    assert!(ProtocolApproval::compare(71, 1, [0; 32], [0; 32]).is_err());
}

#[test]
fn installer_never_infers_package_requests_from_policy() {
    let mut app = App::new();
    app.insert_resource(
        SessionPolicy::parse("movement = true\nread_x = true\ncontact = true").unwrap(),
    );
    assert!(install(&mut app).is_err());
    assert!(!app.world().contains_resource::<Authority>());
    assert!(
        !app.world()
            .contains_resource::<crate::server::live::ReviewedAuthorityEdges>()
    );
}

#[test]
fn duplicate_still_requires_the_declared_delivery_channel() {
    let (mut authority, peer) = fixture(7);
    let input = InputIntent {
        epoch: 1,
        sequence: 9,
        target_tick: 2,
        action: Action::Move(1),
    };
    assert!(authority.enqueue(peer, input, false).is_ok());
    assert_eq!(authority.enqueue(peer, input, true), Err(Refusal::Delivery));
    assert_eq!(authority.peers[&peer].queue.len(), 1);
}

#[test]
fn worker_generation_renewal_preserves_network_epoch_and_rejects_old_reply() {
    let (mut authority, peer) = fixture(7);
    let epoch = authority.identity(peer).unwrap().generation;
    let old = authority.prepare(peer, 9, 1, 9, 750, false).unwrap();
    authority.renew_worker_generation().unwrap();
    assert_eq!(authority.identity(peer).unwrap().generation, epoch);
    assert_eq!(
        authority
            .decide(&old, old.envelope, expected(old.record), 1, 9)
            .unwrap_err(),
        Refusal::Stale
    );
    authority.collect(2).unwrap();
    let renewed = authority.prepare(peer, 10, 1, 10, 750, false).unwrap();
    assert!(renewed.envelope.generation > old.envelope.generation);
    assert_eq!(renewed.epoch, epoch);
    assert!(
        authority
            .decide(&renewed, renewed.envelope, expected(renewed.record), 2, 10)
            .is_ok()
    );
}

#[test]
fn staged_motion_and_counter_plan_rejects_second_part_without_partial_commit() {
    let (mut authority, peer) = fixture(7);
    let prepared = authority.prepare(peer, 9, 1, 9, 750, true).unwrap();
    let mut bad = expected(prepared.record);
    bad[8] = bad[8].wrapping_add(1);
    let before = authority.players[&7];
    let revision = authority.revision;
    assert_eq!(
        authority
            .decide(&prepared, prepared.envelope, bad, 1, 9)
            .unwrap_err(),
        Refusal::Reply
    );
    assert_eq!(authority.players[&7].steps, before.steps);
    assert_eq!(authority.players[&7].hits, before.hits);
    assert_eq!(authority.position, 750);
    assert_eq!(authority.revision, revision);
    authority
        .enqueue(
            peer,
            InputIntent {
                epoch: 1,
                sequence: 99,
                target_tick: 2,
                action: Action::Move(1),
            },
            false,
        )
        .unwrap();
    authority.collect(2).unwrap();
    let valid = authority.prepare(peer, 9, 1, 9, 750, false).unwrap();
    let reply = expected(valid.record);
    let commit = authority
        .decide(&valid, valid.envelope, reply, 2, 9)
        .unwrap();
    assert_eq!(commit.direction, 1);
    assert_eq!(authority.players[&7].steps, before.steps + 1);
    assert!(
        authority
            .decide(&valid, valid.envelope, reply, 2, 9)
            .is_err()
    );
    assert_eq!(authority.players[&7].steps, before.steps + 1);
}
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

#[test]
fn different_player_admission_preserves_existing_owner() {
    let (mut a, p) = fixture(7);
    let original = a.identity(p).unwrap();
    let request = a.prepare(p, 1, 1, 1, 750, false).unwrap();
    let player = a.players[&7];
    let revision = a.revision();
    let mut world = World::new();
    let other = world.spawn_empty().id();
    let admitted = a.admit(other, 10, &auth(8, 10)).unwrap();
    assert_eq!(admitted.player, 8);
    assert_eq!(admitted.replaced_attempt, None);
    assert_eq!(a.identity(p), Some(original));
    assert_eq!(a.owner(), Some(7));
    assert_eq!(a.revision(), revision);
    assert_eq!(a.players[&7].steps, player.steps);
    assert_eq!(a.players[&7].hits, player.hits);
    assert_eq!(a.players[&7].generation, player.generation);
    assert_eq!(a.pending.as_ref(), Some(&request));
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    assert_eq!(commit.player, 7);
    assert_eq!(a.players[&7].steps, player.steps + 1);
    assert_eq!(a.players[&8].steps, 0);
    assert_eq!(a.owner(), Some(7));
    // No product display-name field exists here; this is not a same-name claim.
}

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

#[test]
fn neutral_worker_exchange_preserves_revision_but_advances_validated_counters() {
    let (mut a, peer) = fixture(7);
    a.collect(2).unwrap();
    let revision = a.revision();
    let steps = a.players[&7].steps;
    let hits = a.players[&7].hits;
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 2, 1)
        .unwrap();
    assert_eq!(commit.direction, 0);
    assert_eq!(commit.next_x_mm, 750);
    assert_eq!(commit.revision, revision);
    assert_eq!(a.revision(), revision);
    assert_eq!(a.players[&7].steps, steps + 1);
    assert_eq!(a.players[&7].hits, hits);
    assert!(
        a.decide(&request, request.envelope, expected(request.record), 2, 1)
            .is_err()
    );

    a.enqueue(
        peer,
        InputIntent {
            epoch: 1,
            sequence: 1,
            target_tick: 3,
            action: Action::Move(1),
        },
        false,
    )
    .unwrap();
    a.collect(3).unwrap();
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 3, 1)
        .unwrap();
    assert_eq!(commit.direction, 1);
    assert_eq!(a.revision(), revision + 1);

    a.collect(4).unwrap();
    let request = a.prepare(peer, 1, 1, 1, 750, true).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 4, 1)
        .unwrap();
    assert_eq!(commit.direction, 0);
    assert!(commit.contact_ack);
    assert_eq!(a.revision(), revision + 2);
    assert_eq!(a.players[&7].hits, hits + 1);
}

#[test]
fn physics_pose_reconciliation_counts_each_validated_stride_once() {
    let (mut a, peer) = fixture(7);
    let before = a.revision();
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    assert_eq!(commit.next_x_mm, 740);
    assert_eq!(a.position, 750); // Never publish a predicted pose as a physics sample.
    assert_eq!(a.revision(), before + 1);
    a.observe_pose(740).unwrap(); // Actual prior completed sample at the next Collect.
    assert_eq!(a.position, 740);
    assert_eq!(a.revision(), before + 1);
    assert!(a.motion_pose.is_none());
    a.collect(2).unwrap();
    let request = a.prepare(peer, 1, 1, 1, 740, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 2, 1)
        .unwrap();
    assert_eq!(commit.direction, 0);
    assert_eq!(a.revision(), before + 1);
    a.observe_pose(740).unwrap();
    assert_eq!(a.revision(), before + 1);
}

#[test]
fn five_stride_contact_ack_keeps_following_gap_revision_stable() {
    let mut a = Authority::new(SessionPolicy(7));
    let peer = Entity::PLACEHOLDER;
    a.admit(peer, 9, &auth(7, 9)).unwrap();
    a.owner = Some(7);
    a.observe_pose(-100).unwrap();
    let baseline = a.revision();
    let positions = [-90, -80, -70, -60, -50];
    let mut x = -100;
    for (index, next_x) in positions.into_iter().enumerate() {
        let tick = index as u64 + 1;
        a.observe_pose(x).unwrap();
        a.enqueue(
            peer,
            InputIntent {
                epoch: 1,
                sequence: tick,
                target_tick: tick,
                action: Action::Move(1),
            },
            false,
        )
        .unwrap();
        a.collect(tick).unwrap();
        // NET24: physical begin on the fourth stride; the queued contact is
        // first acknowledged by the fifth ordinary exchange, not repeatedly.
        let contact = tick == 5;
        let request = a.prepare(peer, 1, 1, 1, x, contact).unwrap();
        let commit = a
            .decide(
                &request,
                request.envelope,
                expected(request.record),
                tick,
                1,
            )
            .unwrap();
        assert_eq!(commit.next_x_mm, next_x);
        assert_eq!(commit.contact_ack, contact);
        assert_eq!(a.revision(), baseline + tick);
        x = next_x;
    }
    let final_moving_revision = a.revision();
    a.observe_pose(-50).unwrap();
    assert_eq!(a.revision(), final_moving_revision);
    a.collect(6).unwrap();
    let request = a.prepare(peer, 1, 1, 1, -50, false).unwrap();
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 6, 1)
        .unwrap();
    assert_eq!(commit.direction, 0);
    assert!(!commit.contact_ack);
    assert_eq!(a.players[&7].hits, 1);
    assert_eq!(a.revision(), final_moving_revision);
}

#[test]
fn unmatched_or_stale_pose_credit_keeps_real_physics_revision() {
    let (mut a, peer) = fixture(7);
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    a.decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    let revision = a.revision();
    a.observe_pose(735).unwrap(); // Does not match the validated next pose 740.
    assert_eq!(a.revision(), revision + 1);
    a.observe_pose(740).unwrap(); // Credit was consumed; cannot hide a later change.
    assert_eq!(a.revision(), revision + 2);

    let (mut a, peer) = fixture(7);
    let request = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    a.decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    let revision = a.revision();
    a.collect(2).unwrap();
    a.observe_pose(740).unwrap(); // Missing the expected observation window.
    assert_eq!(a.revision(), revision + 1);
}

fn raw_collect(
    a: &Authority,
    peer: Entity,
    input: InputIntent,
    ordinal: u64,
) -> provenance::CollectedInput {
    provenance::CollectedInput {
        collect_ordinal: ordinal,
        peer,
        player: a.identity(peer).unwrap().player,
        epoch: input.epoch,
        input_sequence: input.sequence,
        target_tick: input.target_tick,
        collected_tick: 2,
        action: input.action,
    }
}
fn complete_provenance_move(a: &mut Authority, peer: Entity) -> Commit {
    let prepared = a.prepare(peer, 1, 1, 1, 750, false).unwrap();
    a.decide(
        &prepared,
        prepared.envelope,
        expected(prepared.record),
        2,
        1,
    )
    .unwrap()
}
#[test]
fn selected_move_keeps_raw_collect_origin() {
    let (mut a, peer) = fixture(7);
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    let source = raw_collect(&a, peer, input, 11);
    a.enqueue_observed(peer, input, false, Some(source))
        .unwrap();
    a.collect(2).unwrap();
    let commit = complete_provenance_move(&mut a, peer);
    assert_eq!(a.take_applied_motion_source(&commit), Some(source));
    assert_eq!(a.take_applied_motion_source(&commit), None);
}
#[test]
fn successful_take_records_exact_mutation() {
    let (mut a, peer) = fixture(7);
    a.owner = None;
    let before = a.revision();
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Take,
    };
    let source = raw_collect(&a, peer, input, 12);
    a.enqueue_observed(peer, input, true, Some(source)).unwrap();
    a.collect(2).unwrap();
    let applied = a.drain_applied_takes();
    assert_eq!(applied.len(), 1);
    assert_eq!(applied[0].source, source);
    assert_eq!(applied[0].before_owner, None);
    assert_eq!(applied[0].after_owner, Some(7));
    assert_eq!(applied[0].before_revision, before);
    assert_eq!(applied[0].after_revision, before + 1);
    assert!(a.drain_applied_takes().is_empty());
}
#[test]
fn duplicate_offer_keeps_original_collect_origin() {
    let (mut a, peer) = fixture(7);
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    let first = raw_collect(&a, peer, input, 13);
    let later = raw_collect(&a, peer, input, 14);
    a.enqueue_observed(peer, input, false, Some(first)).unwrap();
    a.enqueue_observed(peer, input, false, Some(later)).unwrap();
    a.collect(2).unwrap();
    let commit = complete_provenance_move(&mut a, peer);
    assert_eq!(a.take_applied_motion_source(&commit), Some(first));
}
#[test]
fn refused_input_has_no_applied_origin() {
    let (mut a, peer) = fixture(0);
    let input = InputIntent {
        epoch: a.identity(peer).unwrap().generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    let source = raw_collect(&a, peer, input, 15);
    a.enqueue_observed(peer, input, false, Some(source))
        .unwrap();
    let settled = a.collect(2).unwrap();
    assert_eq!(settled[0].refusal, Some(Refusal::Denied));
    let commit = complete_provenance_move(&mut a, peer);
    assert_eq!(commit.direction, 0);
    assert!(a.take_applied_motion_source(&commit).is_none());
    assert!(a.drain_applied_takes().is_empty());
}
#[test]
fn replacement_motion_keeps_new_raw_actor() {
    let (mut a, old) = fixture(7);
    let mut world = World::new();
    let fresh = world.spawn_empty().id();
    let id = a.admit(fresh, 10, &auth(7, 10)).unwrap();
    let stale = InputIntent {
        epoch: 1,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    assert_eq!(a.enqueue(old, stale, false), Err(Refusal::Authentication));
    let take = InputIntent {
        epoch: id.generation,
        sequence: 1,
        target_tick: 2,
        action: Action::Take,
    };
    let motion = InputIntent {
        epoch: id.generation,
        sequence: 2,
        target_tick: 2,
        action: Action::Move(1),
    };
    let take_source = raw_collect(&a, fresh, take, 16);
    let move_source = raw_collect(&a, fresh, motion, 17);
    a.enqueue_observed(fresh, take, true, Some(take_source))
        .unwrap();
    a.enqueue_observed(fresh, motion, false, Some(move_source))
        .unwrap();
    a.collect(2).unwrap();
    let commit = complete_provenance_move(&mut a, fresh);
    assert_eq!(a.take_applied_motion_source(&commit), Some(move_source));
    assert_ne!(move_source.peer, old);
    assert_eq!(move_source.epoch, id.generation);
    assert_eq!(a.drain_applied_takes()[0].source, take_source);
}
