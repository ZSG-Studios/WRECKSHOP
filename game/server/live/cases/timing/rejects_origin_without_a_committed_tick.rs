// The window's origin must be a committed tick: a start that still owes a tick is
// refused. The name is pinned by the inventory and the backlog pipeline.
#[test]
#[should_panic(expected = "H11 start has debt")]
fn rejects_origin_without_a_committed_tick() {
    use crate::server::simulation::{DriverMode, DriverSample, DriverWitness, Tick};

    // A zero second wait never reaches a committed tick.
    assert!(std::panic::catch_unwind(|| Run::h11(0)).is_err());

    let origin = Instant::now();
    let mut real = Time::<Real>::default();
    real.update_with_instant(origin);
    let mut app = App::new();
    app.insert_resource(real)
        .insert_resource(Time::<Fixed>::default())
        .insert_resource(TimeUpdateStrategy::Automatic)
        .insert_resource(Tick::owing(0, 1))
        .insert_resource(DriverWitness(Some(DriverSample {
            phase: SessionState::Open,
            mode: DriverMode::Unbound,
            shared_endpoints: 0,
            origin: Some(Duration::ZERO),
            sampled_elapsed: Some(Duration::ZERO),
            paused_elapsed: Some(Duration::ZERO),
            paused: Some(false),
            admitted_visits: 0,
        })));
    h11::Plan::Aligned(origin).prepare(&mut app);
}
