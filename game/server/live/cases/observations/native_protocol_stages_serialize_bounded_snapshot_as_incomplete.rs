#[test]
fn native_protocol_stages_serialize_bounded_snapshot_as_incomplete() {
    use crate::server::authority::protocol_diagnostics::{DeliveryBinding, DeliveryPhase, DeliveryRow};
    let assets = std::path::PathBuf::from(std::env::var_os("BEVY_ASSET_ROOT").expect("registered native harness assets"));
    assert!(assets.is_absolute());
    let root = assets.parent().unwrap().join("ps3");
    std::fs::create_dir(&root).expect("fresh owned case output");
    let path = root.join("n.jsonl");
    assert!(path.to_string_lossy().encode_utf16().count() + 1 <= 260);
    let identity = CaptureIdentity { run_id: 9_007_199_254_740_993, session_id: 2, process: 3,
        role: crate::shared::diagnostics::Role::Authority };
    let phases = [DeliveryPhase::IssuerRecorded, DeliveryPhase::IssuerRejected, DeliveryPhase::IssuerUnavailable,
        DeliveryPhase::AuthenticatedMismatchPrejoin, DeliveryPhase::AuthenticationRefused,
        DeliveryPhase::AlreadyParticipating, DeliveryPhase::NotAMismatch, DeliveryPhase::VersionUnavailable,
        DeliveryPhase::LookupMatched, DeliveryPhase::LookupMissingOrConsumed, DeliveryPhase::LookupUnavailable,
        DeliveryPhase::FactConstructed, DeliveryPhase::ConstructionUnavailable, DeliveryPhase::FactQueued,
        DeliveryPhase::FactNotQueued];
    let names = ["issuer-recorded", "issuer-rejected", "issuer-unavailable", "authenticated-mismatch-prejoin",
        "authentication-refused", "already-participating", "not-a-mismatch", "version-unavailable",
        "lookup-matched", "lookup-missing-or-consumed", "lookup-unavailable", "fact-constructed",
        "construction-unavailable", "fact-queued", "fact-not-queued"];
    let rows = (0..64).map(|index| DeliveryRow { phase: phases[index % phases.len()],
        binding: (index % 2 == 0).then(|| DeliveryBinding {
            evidence_id: "issue-0123456789abcdef0123456789abcdef".into(),
            native_attempt: 9_007_199_254_740_995, player: 1, ordinal: 2 }),
        tick: (index % 2 == 0).then_some(9_007_199_254_740_997) }).collect();
    let mut owner = NativeProtocolStageCapture::start(&path, identity, 7, 9_007_199_254_740_999).unwrap();
    // Test owns the genuine handle solely to observe writer completion. Production submit/drop is unchanged.
    let writer = owner.writer.take().unwrap();
    owner.submit_after_issuer(Some((rows, 7)), false);
    let deadline = Instant::now() + Duration::from_secs(2);
    while !writer.is_finished() {
        if Instant::now() >= deadline { drop(writer); panic!("native stage writer did not finish within 2s; detached, output preserved"); }
        thread::sleep(Duration::from_millis(1));
    }
    writer.join().unwrap().unwrap();
    let text = std::fs::read_to_string(&path).unwrap();
    let values: Vec<serde_json::Value> = text.lines().map(|line| serde_json::from_str(line).unwrap()).collect();
    assert_eq!(values.len(), 66);
    assert_eq!(values[0]["run"], "9007199254740993");
    assert_eq!(values[0]["hostBirth"], "9007199254740999");
    for (index, row) in values[1..65].iter().enumerate() {
        assert_eq!(row["kind"], "protocolNativeStage");
        assert_eq!(row["stagingOrdinal"], index + 1);
        assert_eq!(row["phase"], names[index % names.len()]);
        assert!(row["clock"].is_null());
        if index % 2 == 0 {
            assert_eq!(row["binding"]["nativeAttempt"], "9007199254740995");
            assert_eq!(row["binding"]["evidenceId"], "issue-0123456789abcdef0123456789abcdef");
            assert_eq!(row["tick"], "9007199254740997");
        } else { assert!(row["binding"].is_null()); assert!(row["tick"].is_null()); }
    }
    let end = &values[65];
    assert_eq!(end["kind"], "protocolNativeStageEnd");
    assert_eq!(end["snapshotAvailable"], true);
    assert_eq!(end["rows"], 64);
    assert_eq!(end["droppedAtCut"], "7");
    assert_eq!(end["issuerFinishOk"], false);
    assert_eq!(end["complete"], false);
    assert_eq!(end["reason"], "authority-footer-delivery-reader-join-unproved");
}
