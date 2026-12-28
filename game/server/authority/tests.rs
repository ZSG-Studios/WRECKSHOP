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
