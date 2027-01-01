#[test]
fn work_before_send_is_critical_work() {
    let work = capture("before-send", |app| {
        app.world_mut().resource_mut::<Delays>().before_send = SLOW;
        step(app, TICK_DURATION);
    });
    assert_eq!(work.len(), 1);
    assert!(work[0].work >= SLOW, "{work:?}");
}
