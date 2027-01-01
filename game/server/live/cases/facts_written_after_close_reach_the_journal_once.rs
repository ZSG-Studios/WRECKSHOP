#[test]
fn facts_written_after_close_reach_the_journal_once() {
    use bevy::ecs::system::RunSystemOnce;

    let path = std::env::temp_dir().join(format!(
        "wreckshop-closed-facts-{}.jsonl",
        std::process::id()
    ));
    let identity = CaptureIdentity {
        run_id: 1,
        session_id: 2,
        process: 3,
        role: crate::shared::diagnostics::Role::Authority,
    };
    let mut world = World::new();
    world.init_resource::<Messages<AuthorityFact>>();
    world.init_resource::<FactJournal>();
    world.insert_resource(Sink::open(&path, identity, None).unwrap());
    world.write_message(AuthorityFact::GamePlayerSlot {
        peer: Entity::PLACEHOLDER,
        remote_id: 9,
        player: 7,
        epoch: 13,
        slot: 2,
        tick: 17,
    });
    world.run_system_once(record_closed_facts).unwrap();
    world.run_system_once(record_closed_facts).unwrap();

    world.init_resource::<lightyear::prelude::NetworkingMetadata>();
    world.add_observer(observe_replacement_transport_close);
    let new = world.spawn_empty().id();
    let old = world.spawn((ClientOf, RemoteId(PeerId::Netcode(9)))).id();
    let join = NativeJoin {
        old_peer: old.to_bits(),
        old_epoch: 13,
        new_peer: new.to_bits(),
        new_epoch: 14,
        player: 7,
    };
    world.write_message(AuthorityFact::PeerActivated {
        peer: new,
        epoch: join.new_epoch,
        player: join.player,
        tick: 18,
        observed_at: Instant::now(),
    });

    let wrong_link = world.spawn((ClientOf, RemoteId(PeerId::Netcode(10)))).id();
    let no_replacement = world.spawn((ClientOf, RemoteId(PeerId::Netcode(11)))).id();
    let request_only = world.spawn((ClientOf, RemoteId(PeerId::Netcode(12)))).id();
    let wrong_reason = world.spawn((ClientOf, RemoteId(PeerId::Netcode(13)))).id();
    let independent_close = world.spawn((ClientOf, RemoteId(PeerId::Netcode(14)))).id();
    let sample = ReplacementTransportSample {
        endpoint: Entity::PLACEHOLDER,
        update: 1,
        native_seconds: 0.0_f64.to_bits(),
    };
    // Simulate the result of the native before/after check for observer coverage.
    for (entity, attempt, initiated) in [
        (old, 9, true),
        (wrong_link, 9, true),
        (request_only, 12, true),
        (wrong_reason, 13, true),
        (independent_close, 14, false),
    ] {
        world.entity_mut(entity).insert(PendingReplacementClose {
            attempt,
            join: Some(NativeJoin { old_peer: entity.to_bits(), ..join }),
            sample,
            initiated,
        });
    }
    // Missing native state in the confirmation step cannot promote the marker.
    confirm_replacement_transport(&mut world.commands(), independent_close);
    world.flush();
    assert!(!world.get::<PendingReplacementClose>(independent_close).unwrap().initiated);
    for entity in [no_replacement, wrong_link, independent_close, old] {
        world.entity_mut(entity).insert(Disconnected {
            reason: DisconnectedReason::ByPeer(None),
        });
    }
    world.entity_mut(wrong_reason).insert(Disconnected {
        reason: DisconnectedReason::UserRequested(None),
    });
    world.entity_mut(old).remove::<Disconnected>().insert(Disconnected {
        reason: DisconnectedReason::ByPeer(None),
    });
    world.flush();
    drop(world);
    let written = std::fs::read_to_string(&path).unwrap();
    std::fs::remove_file(&path).unwrap();
    assert_eq!(written.matches("gamePlayerSlot").count(), 1);
    let slot_row = written
        .lines()
        .find(|line| line.contains(r#""kind":"gamePlayerSlot""#))
        .expect("missing typed slot observation");
    let expected = format!(
        r#""kind":"gamePlayerSlot","peer":{},"remoteId":9,"player":7,"epoch":13,"slot":2,"tick":17}}"#,
        Entity::PLACEHOLDER.to_bits(),
    );
    assert!(slot_row.ends_with(expected.as_str()), "wrong slot observation: {slot_row}");

    let lines: Vec<_> = written.lines().collect();
    let admitted = format!(
        r#""kind":"admittedPeer","peer":{},"epoch":14,"player":7"#,
        new.to_bits(),
    );
    let activation = lines.iter().position(|line| line.contains(admitted.as_str())).unwrap();
    let mut closes = lines.iter().enumerate().filter(|(_, line)| {
        line.contains(r#""kind":"replacementTransportClosed""#)
    });
    let (completion, closed_row) = closes.next().expect("missing native close observation");
    assert!(completion > activation, "close must follow the exact activation");
    let expected = format!(
        r#""kind":"replacementTransportClosed","oldPeer":{},"oldEpoch":13,"newPeer":{},"newEpoch":14,"player":7}}"#,
        old.to_bits(),
        new.to_bits(),
    );
    assert!(closed_row.ends_with(expected.as_str()), "wrong close observation: {closed_row}");
    assert!(closes.next().is_none(), "unexpected second close observation");
}
