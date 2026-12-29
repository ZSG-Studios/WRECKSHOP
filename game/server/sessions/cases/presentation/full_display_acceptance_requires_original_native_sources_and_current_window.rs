#[test]
fn full_display_acceptance_requires_original_native_sources_and_current_window() {
    use crate::shared::diagnostics::{CaptureIdentity, Role};

    let id = |value| NonZeroU64::new(value).unwrap();
    let identity = CaptureIdentity {
        run_id: 11,
        session_id: 12,
        process: 13,
        role: Role::Authority,
    };
    let admission = FullDisplaySource::Admission {
        sequence: 3005,
        tick: 3800,
        peer: 29,
        epoch: 1,
        player: 52,
    };
    let anchor_source = FullDisplaySource::Commit {
        sequence: 9,
        tick: 100,
    };
    let mut request = FullDisplayRequest {
        expected: FullDisplaySettings {
            run: "11".into(),
            session: "12".into(),
            host: id(13),
            viewer_b: id(52),
            anchor: id(2800),
            fences: [4080, 4160, 4240],
            trigger_ticks: [4040, 4120, 4200],
        },
        source_sha256: [5; 32],
        scenario_sha256: [6; 32],
        admission,
        anchor_source,
    };
    let sources = std::collections::VecDeque::from([anchor_source, admission]);
    let (accepted, observed) = decide_full_display(identity, 4000, &request, &sources).unwrap();
    assert_eq!(accepted.anchor.get(), 2800);
    assert_eq!(observed.sequence.get(), 3005);
    assert!(decide_full_display(identity, 4040, &request, &sources).is_err());
    assert!(
        decide_full_display(
            identity,
            4000,
            &request,
            &std::collections::VecDeque::from([admission])
        )
        .is_err()
    );
    assert!(
        decide_full_display(
            CaptureIdentity {
                process: 14,
                ..identity
            },
            4000,
            &request,
            &sources
        )
        .is_err()
    );
    request.expected.viewer_b = id(53);
    assert!(decide_full_display(identity, 4000, &request, &sources).is_err());
}
