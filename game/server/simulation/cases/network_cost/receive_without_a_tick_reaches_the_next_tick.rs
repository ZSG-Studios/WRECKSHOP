#[test]
fn receive_without_a_tick_reaches_the_next_tick() {
    let work = capture("zero-tick", |app| {
        app.world_mut().resource_mut::<Delays>().receive = SLOW;
        step(app, TICK_DURATION / 2);
        app.world_mut().resource_mut::<Delays>().receive = Duration::ZERO;
        step(app, TICK_DURATION);
        step(app, TICK_DURATION);
    });
    assert_eq!(work.len(), 2);
    assert!(work[0].work >= SLOW, "{work:?}");
    assert!(work[1].work < SLOW, "{work:?}");
}
