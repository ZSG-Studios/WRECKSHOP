#[test]
fn disposer_panic_reports_aborted() {
    let mut slot = ConstructionSlot::<u8, &'static str>::new().unwrap();
    slot.start(
        Instant::now() + GUARD,
        || Ok(1),
        |_| panic!("fake disposer panicked"),
    )
    .unwrap();
    let job = slot.job.as_ref().unwrap();
    until(|| {
        job.shared
            .result
            .try_lock()
            .ok()
            .and_then(|result| result.is_some().then_some(()))
    });
    slot.cancel();
    assert!(matches!(next(&mut slot), ConstructionPoll::Aborted));
    let exit = slot.shutdown();
    assert!(!until(|| exit.poll()));
}
