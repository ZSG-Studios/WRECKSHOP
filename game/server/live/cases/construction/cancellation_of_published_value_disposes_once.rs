#[test]
fn cancellation_of_published_value_disposes_once() {
    let (disposed, disposal) = mpsc::channel();
    let mut slot = ConstructionSlot::<u8, &'static str>::new().unwrap();
    slot.start(
        Instant::now() + GUARD,
        || Ok(31),
        move |value| disposed.send((value, thread::current().id())).unwrap(),
    )
    .unwrap();

    // See the race window without claiming the value through poll.
    let job = slot.job.as_ref().unwrap();
    until(|| {
        job.shared
            .result
            .try_lock()
            .ok()
            .and_then(|result| result.is_some().then_some(()))
    });
    slot.cancel();
    let (value, disposer) = disposal.recv_timeout(GUARD).unwrap();
    assert_eq!(value, 31);
    assert_ne!(disposer, thread::current().id());
    assert!(matches!(
        next(&mut slot),
        ConstructionPoll::Cancelled(CancelReason::Stopped)
    ));
    assert!(matches!(
        disposal.try_recv(),
        Err(TryRecvError::Disconnected)
    ));
    assert!(matches!(slot.poll(), ConstructionPoll::Idle));
}
