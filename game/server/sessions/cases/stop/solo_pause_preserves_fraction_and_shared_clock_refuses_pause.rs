#[test]
fn solo_pause_preserves_fraction_and_shared_clock_refuses_pause() {
    let mut solo = open_clock();
    solo.init_resource::<SoloClock>();
    update_clock(&mut solo, 10);
    assert_phase(&solo, 10_000_000);
    solo.world_mut()
        .resource_mut::<SoloClock>()
        .set_paused(true);
    update_clock(&mut solo, 0);
    update_clock(&mut solo, 600);
    assert_clock(&solo, 0, 0);
    assert_phase(&solo, 10_000_000);
    solo.world_mut()
        .resource_mut::<SoloClock>()
        .set_paused(false);
    update_clock(&mut solo, 400);
    assert_clock(&solo, 0, 0);
    assert_phase(&solo, 10_000_000);
    update_clock(&mut solo, 6);
    assert_clock(&solo, 0, 0);
    assert_phase(&solo, 16_000_000);
    update_clock(&mut solo, 1);
    assert_clock(&solo, 1, 0);
    assert_phase(&solo, 333_333);

    // Enter pause just across a boundary. Keep the whole tick owed.
    update_clock(&mut solo, 16);
    assert_clock(&solo, 1, 0);
    assert_phase(&solo, 16_333_333);
    solo.world_mut()
        .resource_mut::<SoloClock>()
        .set_paused(true);
    update_clock(&mut solo, 1);
    assert_clock(&solo, 1, 1);
    assert_phase(&solo, 666_666);
    solo.world_mut()
        .resource_mut::<SoloClock>()
        .set_paused(false);
    update_clock(&mut solo, 0);
    assert_clock(&solo, 2, 0);
    assert_phase(&solo, 666_666);

    let mut shared = open_clock();
    shared.world_mut().spawn(Server);
    shared.init_resource::<SoloClock>();
    shared
        .world_mut()
        .resource_mut::<SoloClock>()
        .set_paused(true);
    update_clock(&mut shared, 0);
    update_clock(&mut shared, 1000);
    assert_clock(&shared, 8, 52);
    assert_phase(&shared, 0);
}
