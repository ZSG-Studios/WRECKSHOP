#[test]
fn send_time_is_critical_work() {
    let work = capture("send", |app| {
        app.world_mut().resource_mut::<Delays>().send = SLOW;
        step(app, TICK_DURATION);
        app.world_mut().resource_mut::<Delays>().send = Duration::ZERO;
        step(app, TICK_DURATION);
    });
    assert_eq!(work.len(), 2);
    assert!(work[0].work >= SLOW, "{work:?}");
    assert!(work[1].work < SLOW, "{work:?}");
}
