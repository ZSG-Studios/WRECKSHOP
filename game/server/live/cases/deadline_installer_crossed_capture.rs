// INERT L194 fixture proposal. A10386B1 API; no execution or registration.
#[test]
fn deadline_installer_crossed_capture() {
    // Existing native-rust-server harness supplies this owned .data assets root.
    let assets=std::fs::canonicalize(std::path::PathBuf::from(
        std::env::var_os("BEVY_ASSET_ROOT").expect("registered server harness required"))).unwrap();
    let repository=std::fs::canonicalize(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap()).unwrap();
    assert!(assets.is_dir() && assets.starts_with(repository.join(".data")),"fixture setup outside owned .data");
    let base=assets.parent().unwrap().join(format!("di6-{}",std::process::id()));
    assert!(!base.exists(),"fixture path must be fresh");
    std::fs::create_dir(&base).unwrap();
    let original=CaptureIdentity {run_id:71,session_id:83,process:97,role:Role::Authority};
    for (index,crossed) in [
        CaptureIdentity {run_id:72,..original},CaptureIdentity {session_id:84,..original},
        CaptureIdentity {process:98,..original},CaptureIdentity {role:Role::Client,..original},
    ].into_iter().enumerate() {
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
    };        let admitted=DeadlineCaptureAdmission {capture:crossed,..admitted};
        assert_eq!(install_deadline_capture(&mut app,admitted).unwrap_err(),"deadline admission differs from actual installed capture tuple");
        assert!(!root.join("Host.trace.jsonl.ws310.jsonl").exists());
        assert!(!root.join("Host.trace.jsonl.protocol-native-stages.jsonl").exists());
    assert!(!app.world().contains_resource::<observations::DeadlineCaptureSelection>());
    assert!(!app.world().contains_resource::<observations::DeadlineCaptureClaim>());
    assert!(!app.world().contains_resource::<NativeProtocolStageCapture>());
    }

}
