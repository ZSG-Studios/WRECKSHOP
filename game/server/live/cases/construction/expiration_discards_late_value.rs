#[test]
fn expiration_discards_late_value() {
    let (entered, observed) = mpsc::channel();
    let (release, gate) = mpsc::channel();
    let (disposed, disposal) = mpsc::channel();
    let mut slot = ConstructionSlot::new().unwrap();
    assert_eq!(
        slot.start(
            Instant::now(),
            || panic!("expired constructor started"),
            |_| {}
        ),
        Err(StartError::Expired)
    );
    slot.start(
        Instant::now() + Duration::from_secs(2),
        move || {
            entered.send(()).unwrap();
            gate.recv_timeout(GUARD).unwrap();
            Ok(19)
        },
        move |value| disposed.send(value).unwrap(),
    )
    .unwrap();
    observed.recv_timeout(GUARD).unwrap();
    until(|| match slot.poll() {
        ConstructionPoll::Pending => None,
        ConstructionPoll::Draining(CancelReason::Expired) => Some(()),
        _ => panic!("constructor escaped its gate"),
    });
    assert!(matches!(disposal.try_recv(), Err(TryRecvError::Empty)));
    release.send(()).unwrap();
    assert_eq!(disposal.recv_timeout(GUARD).unwrap(), 19);
    assert!(matches!(
        next(&mut slot),
        ConstructionPoll::Cancelled(CancelReason::Expired)
    ));
    assert!(matches!(
        disposal.try_recv(),
        Err(TryRecvError::Disconnected)
    ));
    let exit = slot.shutdown();
    assert!(until(|| exit.poll()));
}
