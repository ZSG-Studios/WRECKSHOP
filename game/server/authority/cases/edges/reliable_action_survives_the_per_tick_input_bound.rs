#[test]
fn reliable_action_survives_the_per_tick_input_bound() {
    let mut host = Host::new();
    let peer = host.link(7, 9);
    host.collect();
    let epoch = host.epoch(peer).unwrap();
    // A stall delivers more Moves than one tick takes, then the Take.
    host.offer(peer, epoch + 1, PEER_INPUTS);
    let target_tick = host.tick + 2;
    host.world
        .resource_mut::<Messages<ReceivedInput>>()
        .write(ReceivedInput {
            peer,
            input: InputIntent {
                epoch,
                sequence: PEER_INPUTS as u64 + 1,
                target_tick,
                action: Action::Take,
            },
            reliable: true,
        });
    host.collect();
    assert_eq!(host.world.resource::<Authority>().peers[&peer].queue.len(), 1);
}
