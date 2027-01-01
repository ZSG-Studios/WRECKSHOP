#[test]
fn idle_writer_flushes_rows_before_finish() {
    let path = std::env::temp_dir().join(format!(
        "wreckshop-idle-flush-{}.jsonl",
        std::process::id()
    ));
    let identity = CaptureIdentity {
        run_id: 1,
        session_id: 2,
        process: 3,
        role: crate::shared::diagnostics::Role::Authority,
    };
    let mut sink = Sink::open(&path, identity, None).unwrap();
    // Not one of the row kinds that flush immediately.
    sink.record(Observation::WorkerDisabled);
    let deadline = Instant::now() + std::time::Duration::from_secs(5);
    let mut lines = 0;
    while lines < 2 && Instant::now() < deadline {
        std::thread::sleep(std::time::Duration::from_millis(10));
        lines = std::fs::read_to_string(&path).unwrap().lines().count();
    }
    drop(sink);
    std::fs::remove_file(&path).unwrap();
    assert_eq!(lines, 2, "header and row stay buffered while the writer is idle");
}
