#[test]
fn a_failed_clock_trace_fails_the_capture() {
    let dir = std::env::temp_dir().join(format!("ws-client-clock-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let path = dir.join("client.trace.jsonl");
    // The clock writer only creates a new file, so this one makes it fail.
    std::fs::write(dir.join("client.trace.jsonl.clock.tsv"), "occupied").unwrap();
    let identity = CaptureIdentity {
        run_id: 1,
        session_id: 1,
        process: 3,
        role: Role::Client,
    };
    let (handoff, receiver) = mpsc::sync_channel(1);
    handoff
        .send(CompletedCapture {
            recorder: Recorder::open(&path, identity).unwrap(),
            clock: Some(ClockTrace::new(path, identity, 1.0)),
        })
        .unwrap();

    let error = finish(receiver).unwrap_err();

    assert!(error.starts_with("client clock trace failed: "), "{error}");
    std::fs::remove_dir_all(&dir).unwrap();
}
