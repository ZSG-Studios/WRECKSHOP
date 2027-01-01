#[test]
fn a_control_logs_read_receipt_and_written_in_order() {
    let root = Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap();
    let directory = root
        .join(".data/tmp")
        .join(format!("control-stages-{}", std::process::id()));
    private_process::operation(&directory, "directory", &[]).unwrap();
    let exercise = ControlExercise::AddonDenial;
    let request = format!("control = \"{}\"\nbefore_tick = 10\n", exercise.ids()[0]);
    private_process::operation(
        &directory.join("control-1.request"),
        "write",
        request.as_bytes(),
    )
    .unwrap();

    let (output, written) = mpsc::channel();
    let log = ControlLog::start(Output(output));
    let (request_tx, request_rx) = mpsc::sync_channel(1);
    let (reply_tx, reply_rx) = mpsc::sync_channel(1);
    let mut bridge = Bridge {
        requests: request_tx,
        replies: reply_rx,
        next: 1,
        exercise,
        waiting: false,
        files: None,
        log: log.clone(),
    };
    let mut handoff = ReplyHandoff {
        replies: reply_tx,
        log,
    };
    bridge.prepare_files(&directory).unwrap();
    bridge.poll(&directory).unwrap();
    let (sequence, request) = request_rx.try_recv().unwrap();
    let receipt = Receipt {
        control: request.control,
        tick: 1,
        evidence_id: "case".into(),
        status: "applied",
        effective_mask: 0,
        worker_incarnation: None,
        server_pid: std::process::id(),
        run_id: 1,
        session_id: 1,
        process_identity: 1,
        reason: None,
        scope: "nativeHostOperation",
    };
    assert!(handoff.try_send((sequence, receipt)).is_ok());
    bridge.poll(&directory).unwrap();
    // A repeated control is not logged again.
    bridge.log.record(sequence, Stage::Read);
    bridge.close_files().unwrap();
    drop(bridge);
    drop(handoff);

    let mut text = Vec::new();
    while let Ok(bytes) = written.recv_timeout(Duration::from_secs(2)) {
        text.extend(bytes);
    }
    std::fs::remove_dir_all(&directory).unwrap();
    assert_eq!(
        String::from_utf8(text).unwrap(),
        "host_control sequence=1 stage=read\n\
         host_control sequence=1 stage=receipt\n\
         host_control sequence=1 stage=written\n"
    );
}
