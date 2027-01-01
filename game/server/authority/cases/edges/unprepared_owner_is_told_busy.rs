#[test]
fn unprepared_owner_is_told_busy() {
    fn send(host: &mut Host, peer: Entity, sequence: u64, action: Action) {
        let epoch = host.epoch(peer).unwrap();
        let target_tick = host.tick + 1;
        host.world
            .resource_mut::<Messages<ReceivedInput>>()
            .write(ReceivedInput {
                peer,
                input: InputIntent {
                    epoch,
                    sequence,
                    target_tick,
                    action,
                },
                reliable: !matches!(action, Action::Move(_)),
            });
    }

    let mut host = Host::new();
    host.world.init_resource::<Messages<WorkerResult>>();
    host.world.init_resource::<Messages<AcceptedMotion>>();
    let owner = host.link(7, 9);
    let other = host.link(8, 10);
    host.collect();
    send(&mut host, owner, 1, Action::Take);
    host.collect();
    send(&mut host, owner, 2, Action::Move(1));
    send(&mut host, other, 1, Action::Move(1));
    host.collect();
    // Nothing prepared a worker call, so `decide` settles both moves without one.
    host.world.run_system_once(decide).unwrap();

    let messages = host.world.resource::<Messages<Publication>>();
    let refusal = |peer: Entity, sequence: u64| {
        messages
            .get_cursor()
            .read(messages)
            .find_map(|publication| match publication {
                Publication::Outcome(sent)
                    if sent.peer == peer && sent.outcome.sequence == sequence =>
                {
                    sent.outcome.refusal.clone()
                }
                _ => None,
            })
    };
    assert_eq!(refusal(owner, 2).as_deref(), Some("Busy"));
    assert_eq!(refusal(other, 1).as_deref(), Some("NotOwner"));
}
