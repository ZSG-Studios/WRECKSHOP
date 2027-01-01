#[test]
fn final_tick_is_written_with_its_send_time() {
    let work = capture("stop", |app| {
        let mut delays = app.world_mut().resource_mut::<Delays>();
        delays.send = SLOW;
        delays.exit = true;
        step(app, TICK_DURATION);
        assert!(app.should_exit().is_some());
    });
    assert_eq!(work.len(), 1);
    assert!(work[0].work >= SLOW, "{work:?}");
}
