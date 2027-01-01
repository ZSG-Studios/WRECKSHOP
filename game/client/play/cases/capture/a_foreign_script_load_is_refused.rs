#[test]
fn a_foreign_script_load_is_refused() {
    let dir = std::env::temp_dir().join(format!("ws-client-script-load-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let identity = CaptureIdentity {
        run_id: 1,
        session_id: 1,
        process: 3,
        role: Role::Client,
    };
    let mut recorder = Recorder::open(&dir.join("client.trace.jsonl"), identity).unwrap();
    let mut load = OriginalScriptLoad {
        run: 1,
        session: 1,
        host: 2,
        process: 3,
        sha256: [0; 32],
    };
    assert_eq!(record_script_load(&mut recorder, &load, identity, false), Ok(()));
    assert!(record_script_load(&mut recorder, &load, identity, true).is_err());
    load.process = 4;
    assert!(record_script_load(&mut recorder, &load, identity, false).is_err());
    recorder.finish().unwrap();
    std::fs::remove_dir_all(&dir).unwrap();
}
