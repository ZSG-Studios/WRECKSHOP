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
}
