#[test]
fn ticks_in_one_update_each_carry_receive_time() {
    let work = capture("catch-up", |app| {
        let mut delays = app.world_mut().resource_mut::<Delays>();
        delays.receive = SLOW;
        // A stamp taken at the write would fall after this delay, outside the
        // bounds `capture` checks.
        delays.send = SLOW;
        step(app, TICK_DURATION * 2);
    });
    assert_eq!(work.len(), 2);
    assert!(work.iter().all(|row| row.work >= SLOW), "{work:?}");
    assert_eq!(work[1].tick, work[0].tick + 1);
    assert!(work[0].stamp < work[1].stamp, "{work:?}");
}
