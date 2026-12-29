#[test]
fn single_slot_stays_pending_and_claims_once() {
    let (entered, observed) = mpsc::channel();
    let (release, gate) = mpsc::channel();
    let mut slot = ConstructionSlot::new().unwrap();
    slot.start(
        Instant::now() + GUARD,
        move || {
            entered.send(()).unwrap();
            gate.recv_timeout(GUARD).unwrap();
            Ok(27)
        },
        |_| panic!("claimed value was also disposed"),
    )
    .unwrap();
    observed.recv_timeout(GUARD).unwrap();
    assert!(matches!(slot.poll(), ConstructionPoll::Pending));
    assert_eq!(
        slot.start(
            Instant::now() + GUARD,
            || panic!("duplicate construction"),
            |_| {}
        ),
        Err(StartError::Busy)
    );
    release.send(()).unwrap();
    assert!(matches!(
        next(&mut slot),
        ConstructionPoll::Completed(Ok(27))
    ));
    assert!(matches!(slot.poll(), ConstructionPoll::Idle));
    let exit = slot.shutdown();
    assert!(until(|| exit.poll()));
}
