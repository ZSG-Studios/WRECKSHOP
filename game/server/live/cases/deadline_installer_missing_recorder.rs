// INERT L194 fixture proposal. A10386B1 API; no execution or registration.
#[test]
fn deadline_installer_missing_recorder() {
    // Existing native-rust-server harness supplies this owned .data assets root.
    let assets=std::fs::canonicalize(std::path::PathBuf::from(
        std::env::var_os("BEVY_ASSET_ROOT").expect("registered server harness required"))).unwrap();
    let repository=std::fs::canonicalize(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap()).unwrap();
    assert!(assets.is_dir() && assets.starts_with(repository.join(".data")),"fixture setup outside owned .data");
    let root=assets.parent().unwrap().join(format!("di2-{}",std::process::id()));
    assert!(!root.exists(),"fixture path must be fresh");
    std::fs::create_dir(&root).unwrap();
    assert!(root.join("Host.trace.jsonl.protocol-native-stages.jsonl").as_os_str().encode_wide().count()+1<=260,
        "fixture setup path exceeds the real installer route budget");
    let capture=CaptureIdentity {run_id:71,session_id:83,process:97,role:Role::Authority};
    let trace=root.join("Host.trace.jsonl");
    let recorder=Recorder::open(&trace,capture).unwrap();
    let sink=observations::Sink::open(&root.join("Host.trace.jsonl.authority.jsonl"),capture,None).unwrap();
    let mut app=App::new();
    app.insert_resource(recorder).insert_resource(sink);
    // Actual opened recorders do not substitute for the required accepted binding.
    let admitted=DeadlineCaptureAdmission {
        capture,
        selection:worker::DeadlineSelection {run:71,session:83,host_pid:0,host_birth:0,first_tick:11,last_tick:13,limit:32},
        owned_root:root.clone(),host_trace:trace.clone(),
    };
    assert_eq!(install_deadline_capture(&mut app,admitted).unwrap_err(),"actual Host recorder is unavailable");
    assert!(trace.is_file());
    assert!(!root.join("Host.trace.jsonl.ws310.jsonl").exists());
    assert!(!root.join("Host.trace.jsonl.protocol-native-stages.jsonl").exists());
    assert!(!app.world().contains_resource::<observations::DeadlineCaptureSelection>());
    assert!(!app.world().contains_resource::<observations::DeadlineCaptureClaim>());
    assert!(!app.world().contains_resource::<NativeProtocolStageCapture>());
}
