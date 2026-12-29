#[test]
fn cold_host_stays_idle_without_live_installation() {
    let mut host = headless();
    let period = Duration::from_nanos(16_666_667);
    let world = host.world_mut();
    assert_eq!(world.resource::<Time<Fixed>>().timestep(), period);
    assert_eq!(world.resource::<TickDuration>().0, period);
    assert_eq!(
        *world.resource::<State<SessionState>>().get(),
        SessionState::Idle
    );
    assert_eq!(world.resource::<Tick>().committed(), 0);
    assert!(!world.contains_resource::<Worker>());
    assert_eq!(world.query::<&Session>().iter(world).count(), 0);
}
