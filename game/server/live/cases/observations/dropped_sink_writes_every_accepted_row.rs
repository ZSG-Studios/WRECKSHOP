#[test]
fn dropped_sink_writes_every_accepted_row() {
    let path = std::env::temp_dir().join(format!(
        "wreckshop-dropped-sink-{}.jsonl",
        std::process::id()
    ));
    let identity = CaptureIdentity {
        run_id: 1,
        session_id: 2,
        process: 3,
        role: crate::shared::diagnostics::Role::Authority,
    };
    let mut sink = Sink::open(&path, identity, None).unwrap();
    for _ in 0..1000 {
        sink.record(Observation::WorkerDisabled);
    }
    drop(sink);
    let written = std::fs::read_to_string(&path).unwrap();
    std::fs::remove_file(&path).unwrap();
    assert_eq!(written.lines().count(), 1001);
    assert!(written.ends_with('\n'));
}
