#[test]
fn native_protocol_stage_missing_snapshot_retains_unknowns() {
    use crate::server::authority::protocol_diagnostics::{DeliveryPhase, DeliveryRow};
    let assets = std::path::PathBuf::from(std::env::var_os("BEVY_ASSET_ROOT").expect("registered native harness assets"));
    assert!(assets.is_absolute());
    let root = assets.parent().unwrap().join("ps4");
    std::fs::create_dir(&root).expect("fresh owned case output");
    let identity = CaptureIdentity { run_id: 1, session_id: 2, process: 3,
        role: crate::shared::diagnostics::Role::Authority };
    for mode in 0..3 {
        let path = root.join(format!("{mode}.jsonl"));
        assert!(path.to_string_lossy().encode_utf16().count() + 1 <= 260);
        let mut owner = NativeProtocolStageCapture::start(&path, identity, 7, 11).unwrap();
        let writer = owner.writer.take().unwrap();
        match mode {
            0 => drop(owner),
            1 => owner.submit_after_issuer(None, false),
            2 => owner.submit_after_issuer(Some(((0..65).map(|_| DeliveryRow {
                phase: DeliveryPhase::LookupUnavailable, binding: None, tick: None }).collect(), 0)), true),
            _ => unreachable!(),
        }
        let deadline = Instant::now() + Duration::from_secs(2);
        while !writer.is_finished() {
            if Instant::now() >= deadline { drop(writer); panic!("native stage partial-output writer did not finish within 2s; detached, output preserved"); }
            thread::sleep(Duration::from_millis(1));
        }
        writer.join().unwrap().unwrap();
        let text = std::fs::read_to_string(&path).unwrap();
        let values: Vec<serde_json::Value> = text.lines().map(|line| serde_json::from_str(line).unwrap()).collect();
        assert_eq!(values.len(), 2);
        let end = &values[1];
        assert_eq!(end["snapshotAvailable"], false);
        assert_eq!(end["rows"], 0);
        assert!(end["droppedAtCut"].is_null());
        if mode == 1 { assert_eq!(end["issuerFinishOk"], false); }
        else { assert!(end["issuerFinishOk"].is_null()); }
        assert_eq!(end["complete"], false);
        assert_eq!(end["reason"], "authority-footer-delivery-reader-join-unproved");
    }
}
