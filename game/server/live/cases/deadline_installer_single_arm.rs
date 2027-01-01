// INERT L194 fixture proposal. A10386B1 API; no execution or registration.
#[test]
fn deadline_installer_single_arm() {
    // Existing native-rust-server harness supplies this owned .data assets root.
    let assets=std::fs::canonicalize(std::path::PathBuf::from(
        std::env::var_os("BEVY_ASSET_ROOT").expect("registered server harness required"))).unwrap();
    let repository=std::fs::canonicalize(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap()).unwrap();
    assert!(assets.is_dir() && assets.starts_with(repository.join(".data")),"fixture setup outside owned .data");
    let root=assets.parent().unwrap().join(format!("di8-{}",std::process::id()));
    assert!(!root.exists(),"fixture path must be fresh");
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
    };
    app.insert_resource(crate::server::authority::issuer::IssuedAttempts::default());
    let again=DeadlineCaptureAdmission {capture:admitted.capture,selection:admitted.selection,
        owned_root:admitted.owned_root.clone(),host_trace:admitted.host_trace.clone()};
    install_deadline_capture(&mut app,admitted).unwrap();
    let selected=&app.world().resource::<observations::DeadlineCaptureSelection>().selection;
    assert_eq!((selected.run,selected.session,selected.first_tick,selected.last_tick,selected.limit),(71,83,11,13,32));
    assert_eq!(selected.host_pid,std::process::id());
    assert!(selected.host_birth>0);
    assert!(app.world().contains_resource::<observations::DeadlineCaptureClaim>());
    assert!(app.world().contains_resource::<NativeProtocolStageCapture>());
    // This API does not start Worker or the later DeadlineSidecar constructor.
    assert!(!app.world().contains_resource::<Worker>());
    assert!(!app.world().contains_resource::<observations::DeadlineSidecar>());
    assert!(!root.join("Host.trace.jsonl.ws310.jsonl").exists());
    assert!(root.join("Host.trace.jsonl.protocol-native-stages.jsonl").is_file());
    // No authority schedule or LocalIssuer has started in this fixture.
    assert!(app.world().resource::<crate::server::authority::issuer::IssuedAttempts>().delivery_snapshot().is_some());
    assert_eq!(install_deadline_capture(&mut app,again).unwrap_err(),"repeated deadline capture selection");
}
