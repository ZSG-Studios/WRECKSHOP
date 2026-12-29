#[test]
fn constructor_failure_is_delivered_once() {
    let mut slot = ConstructionSlot::new().unwrap();
    slot.start(
        Instant::now() + GUARD,
        || Err("fake constructor failed"),
        |_| panic!("failure produced a disposable value"),
    )
    .unwrap();
    assert!(matches!(
        next(&mut slot),
        ConstructionPoll::Completed(Err("fake constructor failed"))
    ));
    assert!(matches!(slot.poll(), ConstructionPoll::Idle));
    let exit = slot.shutdown();
    assert!(until(|| exit.poll()));
}
