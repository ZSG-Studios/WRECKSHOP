#[test]
fn post_spawn_failure_keeps_child_identity_through_retirement() {
    // Listing this harness creates an original child without running any case.
    let mut command = Command::new(std::env::current_exe().unwrap());
    command
        .arg("--list")
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null());
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        command.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
    }
    let mut child = command.spawn().unwrap();
    let original_pid = child.id();
    // Make a resample after retirement distinguishable even on a coarse clock.
    let observed_at = Instant::now() - Duration::from_millis(1);
    let mut finish_calls = 0;
    let failure = SpawnFailure::after_child(
        io::ErrorKind::WouldBlock.into(),
        observed_at,
        &mut child,
        |retired| {
            finish_calls += 1;
            assert_eq!(retired.id(), original_pid);
            assert!(retired.try_wait().unwrap().is_some());
        },
    );

    assert_eq!(failure.pid, Some(original_pid));
    assert_eq!(failure.at, observed_at);
    assert!(matches!(failure.reason, Failure::Launch(io::ErrorKind::WouldBlock)));
    assert_eq!(finish_calls, 1);
    assert!(child.try_wait().unwrap().is_some());

    let (events, samples) = mpsc::sync_channel(1);
    let drops = Arc::new(AtomicU64::new(0));
    let trace = BootTrace::new(1, events, Arc::clone(&drops));
    let mut recovery = None;
    record_attempt_failure(Some(&trace), &mut recovery, 3, failure.pid, failure.at);

    let sample = samples.try_recv().unwrap();
    assert_eq!(sample.phase, BootPhase::AttemptFailed);
    assert_eq!(sample.at, observed_at);
    assert_eq!(sample.incarnation, Some(3));
    assert_eq!(sample.pid, Some(original_pid));
    assert_eq!(sample.success, Some(false));
    assert_eq!(recovery, Some(observed_at));
    assert_eq!(drops.load(Ordering::Relaxed), 0);

    let next_at = observed_at + Duration::from_millis(2);
    record_attempt_failure(Some(&trace), &mut recovery, 4, None, next_at);
    let sample = samples.try_recv().unwrap();
    assert_eq!(sample.phase, BootPhase::AttemptFailed);
    assert_eq!(sample.at, next_at);
    assert_eq!(sample.incarnation, Some(4));
    assert_eq!(sample.pid, None);
    assert_eq!(sample.success, Some(false));
    assert_eq!(recovery, Some(observed_at));
    assert_eq!(drops.load(Ordering::Relaxed), 0);
}
