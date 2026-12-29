#[test]
fn full_display_settings_writer_uses_retained_values_after_request_shadow_changes() {
    use super::{FullDisplayRequest, FullDisplaySettings, FullDisplaySource};
    let id = |value| std::num::NonZeroU64::new(value).unwrap();
    let retained = FullDisplaySettings {
        run: "11".into(),
        session: "12".into(),
        host: id(13),
        viewer_b: id(52),
        anchor: id(2800),
        fences: [4080, 4160, 4240],
        trigger_ticks: [4040, 4120, 4200],
    };
    let mut shadow = retained.clone();
    shadow.viewer_b = id(99);
    shadow.anchor = id(100);
    let request = FullDisplayRequest {
        expected: shadow,
        source_sha256: [7; 32],
        scenario_sha256: [8; 32],
        admission: FullDisplaySource::Admission {
            sequence: 27,
            tick: 3800,
            peer: 19,
            epoch: 2,
            player: 52,
        },
        anchor_source: FullDisplaySource::Commit {
            sequence: 3,
            tick: 100,
        },
    };
    let mut bytes = Vec::new();
    row(
        &mut bytes,
        Sequenced {
            sequence: 42,
            observation: Observation::ViewerDisplaySettings {
                tick: 4000,
                request,
                accepted: Some(retained),
                refusal: None,
            },
        },
    )
    .unwrap();
    let json = String::from_utf8(bytes).unwrap();
    for field in [
        "\"sequence\":42",
        "\"result\":\"accepted\"",
        "\"viewer\":52",
        "\"anchorTick\":2800",
        "\"bPeer\":19",
        "\"bEpoch\":2",
        "\"admissionSequence\":27",
    ] {
        assert!(json.contains(field), "{json}");
    }
    assert!(!json.contains("\"viewer\":99"));
    assert!(!json.contains("\"anchorTick\":100"));
}
