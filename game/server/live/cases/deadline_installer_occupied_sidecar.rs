// INERT L194 fixture proposal. A10386B1 API; no execution or registration.
#[test]
fn deadline_installer_occupied_sidecar() {
    // Existing native-rust-server harness supplies this owned .data assets root.
    let assets=std::fs::canonicalize(std::path::PathBuf::from(
        std::env::var_os("BEVY_ASSET_ROOT").expect("registered server harness required"))).unwrap();
    let repository=std::fs::canonicalize(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap()).unwrap();
    assert!(assets.is_dir() && assets.starts_with(repository.join(".data")),"fixture setup outside owned .data");
    let base=assets.parent().unwrap().join(format!("di7-{}",std::process::id()));
    assert!(!base.exists(),"fixture path must be fresh");
    std::fs::create_dir(&base).unwrap();
    for (index,leaf,reason) in [
        (0,"Host.trace.jsonl.ws310.jsonl","deadline sidecar already exists"),
        (1,"Host.trace.jsonl.protocol-native-stages.jsonl","native stage sidecar already exists"),
    ] {
        let root=base.join(index.to_string());
        std::fs::create_dir(&root).unwrap();
    assert!(root.join("Host.trace.jsonl.protocol-native-stages.jsonl").as_os_str().encode_wide().count()+1<=260,
        "fixture setup path exceeds the real installer route budget");
    let capture=CaptureIdentity {run_id:71,session_id:83,process:97,role:Role::Authority};
    let trace=root.join("Host.trace.jsonl");
    let authority=root.join("Host.trace.jsonl.authority.jsonl");
    let recorder=Recorder::open(&trace,capture).unwrap();
    let sink=observations::Sink::open(&authority,capture,None).unwrap();
    let mut app=App::new();
    app.insert_resource(recorder).insert_resource(sink);
    // Typed precondition seeded from actual successful open operands. This
    // isolates installer association; it does not call install_recorder.
    app.insert_resource(AcceptedDeadlineRecorder {capture,trace:trace.clone()});
    let admitted=DeadlineCaptureAdmission {
        capture,
        selection:worker::DeadlineSelection {run:71,session:83,host_pid:0,host_birth:0,first_tick:11,last_tick:13,limit:32},
        owned_root:root.clone(),host_trace:trace.clone(),
    };        let occupied=root.join(leaf);
        let mut file=std::fs::OpenOptions::new().create_new(true).write(true).open(&occupied).unwrap();
        file.write_all(b"retained-original-sentinel\n").unwrap();
        drop(file);
        assert_eq!(install_deadline_capture(&mut app,admitted).unwrap_err(),reason);
        assert_eq!(std::fs::read(&occupied).unwrap().as_slice(),b"retained-original-sentinel\n");
        let other=if index==0 {"Host.trace.jsonl.protocol-native-stages.jsonl"}else{"Host.trace.jsonl.ws310.jsonl"};
        assert!(!root.join(other).exists());
    assert!(!app.world().contains_resource::<observations::DeadlineCaptureSelection>());
    assert!(!app.world().contains_resource::<observations::DeadlineCaptureClaim>());
    assert!(!app.world().contains_resource::<NativeProtocolStageCapture>());
    }

}
