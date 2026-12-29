#[test]
fn saturated_sink_preserves_result() {
    let (sender, receiver) = mpsc::sync_channel(1);
    let drops = Arc::new(AtomicU64::new(0));
    let trace = BootTrace::new(2, sender, Arc::clone(&drops));
    let ordinary_result: Result<u8, ()> = Ok(7);
    BootTrace::record(Some(&trace), BootPhase::Handoff, None, None, None);
    BootTrace::record(
        Some(&trace),
        BootPhase::EnqueueResult,
        None,
        None,
        Some(true),
    );
    assert_eq!(ordinary_result, Ok(7));
    assert_eq!(drops.load(Ordering::Relaxed), 1);
    assert_eq!(receiver.try_recv().unwrap().phase, BootPhase::Handoff);
}
