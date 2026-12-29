#[test]
fn stock_clock_misses_sixtieth_tick_after_stall() {
    let mut host = App::new();
    host.add_plugins((
        MinimalPlugins,
        bevy::state::app::StatesPlugin,
        ServerPlugins::default(),
    ))
    .init_resource::<FixedVisits>()
    .add_systems(FixedLast, observe_fixed);
    host.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO));
    host.finish();
    host.cleanup();
    host.update();
    update_clock(&mut host, 1000);
    let world = host.world();
    // Stock Bevy clamps virtual time to 250 ms. The stock Lightyear
    // duration fits 14 whole steps into that interval.
    assert_eq!(world.resource::<FixedVisits>().0, 14);
    assert_eq!(world.resource::<LocalTimeline>().tick().0, 14);
}
