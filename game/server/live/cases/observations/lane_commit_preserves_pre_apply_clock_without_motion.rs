#[test]
fn lane_commit_preserves_pre_apply_clock_without_motion() {
    use crate::server::simulation::{MotionOutcome, TickRecord};

    let stationary = TickRecord {
        tick: 3150,
        request_id: None,
        committed_direction: None,
        motion_source: None,
        #[cfg(all(windows, debug_assertions))]
        pre_apply_qpc: Some((9_007_199_254_740_993, 10_000_000)),
        motion: MotionOutcome::NoAcceptedReply,
        before_x_mm: 100,
        after_x_mm: 100,
        began: false,
        ended: false,
        overlapping: false,
        scheduled: 3150,
        debt: 0,
        critical_work: std::time::Duration::ZERO,
    };
    let moving = TickRecord {
        request_id: Some(81),
        committed_direction: Some(1),
        motion: MotionOutcome::Queued,
        after_x_mm: 110,
        ..stationary
    };
    let encode = |record: &TickRecord| {
        let mut bytes = Vec::new();
        let snapshot = Snapshot {
            body_id: 1,
            position_mm: [record.after_x_mm, 0, 0],
            owner: Some(2),
            revision: 4,
            contacts: 0,
        };
        row(
            &mut bytes,
            Sequenced {
                sequence: 9,
                observation: Observation::lane_commit(record, Some(0), Some(snapshot), "observed"),
            },
        )
        .unwrap();
        String::from_utf8(bytes).unwrap()
    };
    let idle_row = encode(&stationary);
    let moving_row = encode(&moving);
    assert!(idle_row.contains(concat!(
        "\"snapshot\":{\"bodyId\":1,\"positionMm\":[100, 0, 0],",
        "\"owner\":2,\"revision\":4,\"contacts\":0},\"snapshotStatus\":\"observed\""
    )));
    assert!(moving_row.contains("\"positionMm\":[110, 0, 0]"));
    assert!(idle_row.contains("\"tick\":3150,\"requestId\":null,\"committedDirection\":null,\"beforeXMm\":100,\"afterXMm\":100"));
    assert!(moving_row.contains("\"tick\":3150,\"requestId\":81,\"committedDirection\":1,\"beforeXMm\":100,\"afterXMm\":110"));

    #[cfg(all(windows, debug_assertions))]
    {
        for json in [&idle_row, &moving_row] {
            assert!(json.contains(",\"preApplyQpc\":9007199254740993,\"preApplyQpcHz\":10000000"));
        }
        let no_sample = encode(&TickRecord { pre_apply_qpc: None, ..stationary });
        assert!(!no_sample.contains("preApplyQpc"));
    }
    #[cfg(not(all(windows, debug_assertions)))]
    for json in [idle_row, moving_row] {
        assert!(!json.contains("preApplyQpc"));
    }
}
