#[test]
fn worker_errors_reach_the_host_log_as_one_line() {
    // The first error is at the start, so a flood keeps the start.
    let mut flood = b"first\nhost_validator_fixture \"forged\"\n".to_vec();
    flood.resize(STDERR_LIMIT as usize + 5, b'x');
    let (kept, dropped) = capture_stderr(flood.as_slice());
    assert_eq!(kept, flood[..STDERR_LIMIT as usize]);
    assert_eq!(dropped, 5);

    // Worker text cannot start a line of its own in the Host log.
    assert_eq!(
        stderr_report(4, 7, b"first\nhost_validator_fixture \"forged\"\n", 5).as_deref(),
        Some(
            r#"worker_stderr incarnation=4 pid=7 dropped_bytes=5 text="first\nhost_validator_fixture \"forged\"""#
        )
    );
    assert_eq!(stderr_report(4, 7, b"", 0), None);

    // This harness refuses `--live` and names that option in its error.
    let Ok(worker) = Worker::spawn(&held_config(), HELD_ENVELOPE.incarnation, None) else {
        panic!("the worker did not start");
    };
    let (kept, _) = worker.stderr.recv_timeout(Duration::from_secs(30)).unwrap();
    let text = String::from_utf8_lossy(&kept);
    assert!(text.contains("live"), "{text}");
}
