#[test]
fn headless_host_catches_up_without_losing_ticks_and_closes_once() {
    let mut host = headless();
    host.world_mut()
        .resource_mut::<NextState<SessionState>>()
        .set(SessionState::Open);
    host.update();
    let world = host.world_mut();
    assert_eq!(world.query::<&Session>().iter(world).count(), 1);
    host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::from_secs(1)));
    host.update();
    let tick = host.world().resource::<Tick>();
    assert_eq!((tick.committed(), tick.outstanding()), (8, 52));
    host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO));
    for _ in 0..7 {
        host.update();
    }
    let tick = host.world().resource::<Tick>();
    assert_eq!((tick.committed(), tick.outstanding()), (60, 0));
    host.world_mut()
        .resource_mut::<NextState<SessionState>>()
        .set(SessionState::Closed);
    host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::from_secs(1)));
    host.update();
    let world = host.world_mut();
    assert_eq!(world.query::<&Session>().iter(world).count(), 0);
    assert_eq!(world.resource::<Tick>().committed(), 60);
}
