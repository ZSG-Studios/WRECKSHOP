#[test]
fn pending_drop_observes_executor_exit_after_disposal() {
    let (entered, observed) = mpsc::channel();
    let (release, gate) = mpsc::channel();
    let (disposing, disposal) = mpsc::channel();
    let (finish, disposal_gate) = mpsc::channel();
    let mut slot = ConstructionSlot::<u8, &'static str>::new().unwrap();
    slot.start(
        Instant::now() + GUARD,
        move || {
            entered.send(()).unwrap();
            gate.recv_timeout(GUARD).unwrap();
            Ok(44)
        },
        move |value| {
            disposing.send(value).unwrap();
            disposal_gate.recv_timeout(GUARD).unwrap();
        },
    )
    .unwrap();
    observed.recv_timeout(GUARD).unwrap();
    let exit = slot.exit_observer();
    drop(slot);
    assert_eq!(exit.poll(), None);
    release.send(()).unwrap();
    assert_eq!(disposal.recv_timeout(GUARD).unwrap(), 44);
    assert_eq!(exit.poll(), None);
    finish.send(()).unwrap();
    assert!(until(|| exit.poll()));
    assert!(matches!(
        disposal.try_recv(),
        Err(TryRecvError::Disconnected)
    ));
}
