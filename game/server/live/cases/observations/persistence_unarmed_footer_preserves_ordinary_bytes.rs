#[test]
fn persistence_unarmed_footer_preserves_ordinary_bytes() {
    fn finish_bounded(sink: Sink) {
        let finish = thread::spawn(move || sink.finish(0, false));
        let deadline = Instant::now() + Duration::from_secs(2);
        while !finish.is_finished() {
            if Instant::now() >= deadline { drop(finish); panic!("authority Sink finish did not return within 2s; detached, output preserved"); }
            thread::sleep(Duration::from_millis(1));
        }
        finish.join().unwrap().unwrap();
    }
    let assets = std::path::PathBuf::from(std::env::var_os("BEVY_ASSET_ROOT").expect("registered native harness assets"));
    assert!(assets.is_absolute());
    let root = assets.parent().unwrap().join("ps1");
    std::fs::create_dir(&root).expect("fresh owned case output");
    let path = root.join("a.jsonl");
    assert!(path.to_string_lossy().encode_utf16().count() + 1 <= 260);
    let identity = CaptureIdentity { run_id: 1, session_id: 2, process: 3,
        role: crate::shared::diagnostics::Role::Authority };
    let sink = Sink::open(&path, identity, None).unwrap();
    assert!(sink.protocol_queue.is_none());
    finish_bounded(sink);
    // Frozen ordinary wire bytes, including the original counters and newline.
    assert_eq!(std::fs::read(&path).unwrap(), concat!(
        "{\"kind\":\"authorityCapture\",\"schemaVersion\":1,\"runId\":1,\"sessionId\":2,\"process\":3}\n",
        "{\"kind\":\"end\",\"attempted\":0,\"written\":0,\"droppedRecords\":0,\"incompleteTicks\":0,\"workerTelemetryDrops\":0,\"lastTick\":0,\"stopComplete\":false,\"complete\":false}\n"
    ).as_bytes());
    let mut armed = Sink::open(&root.join("b.jsonl"), identity, None).unwrap();
    armed.arm_protocol_queue().unwrap();
    assert_eq!(armed.arm_protocol_queue(), Err("Protocol delivery capture was not armed at startup"));
    finish_bounded(armed);
    let mut late = Sink::open(&root.join("c.jsonl"), identity, None).unwrap();
    late.record(Observation::WorkerDisabled);
    assert_eq!(late.arm_protocol_queue(), Err("Protocol delivery capture was not armed at startup"));
    assert!(late.protocol_queue.is_none());
    finish_bounded(late);
}
