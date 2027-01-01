#[test]
fn work_after_receive_is_critical_work() {
    let work = capture("after-receive", |app| {
        app.world_mut().resource_mut::<Delays>().after_receive = SLOW;
        step(app, TICK_DURATION);
    });
    assert_eq!(work.len(), 1);
    assert!(work[0].work >= SLOW, "{work:?}");
}
