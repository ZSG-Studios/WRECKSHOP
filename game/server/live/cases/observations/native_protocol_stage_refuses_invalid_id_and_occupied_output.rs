#[test]
fn native_protocol_stage_refuses_invalid_id_and_occupied_output() {
    use crate::server::authority::protocol_diagnostics::{DeliveryBinding, DeliveryPhase, DeliveryRow};
    let assets = std::path::PathBuf::from(std::env::var_os("BEVY_ASSET_ROOT").expect("registered native harness assets"));
    assert!(assets.is_absolute());
    let root = assets.parent().unwrap().join("ps5");
    std::fs::create_dir(&root).expect("fresh owned case output");
    let identity = CaptureIdentity { run_id: 1, session_id: 2, process: 3,
        role: crate::shared::diagnostics::Role::Authority };
    let occupied = root.join("o.jsonl");
    assert!(occupied.to_string_lossy().encode_utf16().count() + 1 <= 260);
    std::fs::write(&occupied, b"preserve-original").unwrap();
    let error = NativeProtocolStageCapture::start(&occupied, identity, 7, 11).err().expect("create-only refusal");
    assert_eq!(error.kind(), io::ErrorKind::AlreadyExists);
    assert_eq!(std::fs::read(&occupied).unwrap(), b"preserve-original");
    for (index, id) in ["issue-short", "issue-0123456789ABCDEF0123456789ABCDEF", "bad\"id"].into_iter().enumerate() {
        let path = root.join(format!("{index}.jsonl"));
        assert!(path.to_string_lossy().encode_utf16().count() + 1 <= 260);
        let mut owner = NativeProtocolStageCapture::start(&path, identity, 7, 11).unwrap();
        let writer = owner.writer.take().unwrap();
        owner.submit_after_issuer(Some((vec![DeliveryRow { phase: DeliveryPhase::LookupMatched,
            binding: Some(DeliveryBinding { evidence_id: id.into(), native_attempt: 1, player: 1, ordinal: 1 }),
            tick: Some(4) }], 0)), true);
        let deadline = Instant::now() + Duration::from_secs(2);
        while !writer.is_finished() {
            if Instant::now() >= deadline { drop(writer); panic!("native stage invalid-ID writer did not finish within 2s; detached, output preserved"); }
            thread::sleep(Duration::from_millis(1));
        }
        assert_eq!(writer.join().unwrap().unwrap_err().kind(), io::ErrorKind::InvalidData);
        let text = std::fs::read_to_string(&path).unwrap();
        assert!(!text.contains("protocolNativeStageEnd"));
        assert!(!text.contains("\"complete\":true"));
    }
}
