#[test]
fn paired_stall_records_and_reconciles_tick_debt() {
    let authority_bytes = CaptureBytes::default();
    let client_bytes = CaptureBytes::default();
    let mut authority = Recorder::start_writer(
        authority_bytes.clone(),
        capture_identity(Role::Authority, 31),
    )
    .unwrap();
    let mut client =
        Recorder::start_writer(client_bytes.clone(), capture_identity(Role::Client, 32)).unwrap();

    for (elapsed_ms, sample) in [
        (0, tick_sample(100, 100, 100, 0, 2)),
        (1_000, tick_sample(101, 160, 101, 59, 1_000)),
        (1_100, tick_sample(166, 166, 166, 0, 2)),
    ] {
        assert_eq!(
            authority.record_at(sample, Duration::from_millis(elapsed_ms)),
            RecordStatus::Queued
        );
    }
    assert_eq!(
        client.record_at(
            Sample::Frame(Frame {
                frame: 301,
                epoch: Some(8),
                confirmed_tick: Some(101),
                app_interval: Metric::Measured(Duration::from_secs(1)),
                cpu_time: Metric::Measured(Duration::from_millis(3)),
                input_sample: Metric::Unavailable(Unavailable::NotSampled),
                render_extent: Metric::Measured([1280, 720]),
                output_extent: Metric::Measured([1280, 720]),
                quality_profile: Metric::Measured(2),
                present_interval: Metric::Unavailable(Unavailable::Unsupported),
                gpu_time: Metric::Unavailable(Unavailable::Unsupported),
                display_millihz: Metric::Unavailable(Unavailable::NotSampled),
                input_to_visible: Metric::Unavailable(Unavailable::NotSampled),
            }),
            Duration::from_secs(1),
        ),
        RecordStatus::Queued
    );
    authority.finish().unwrap();
    client.finish().unwrap();

    let authority_trace = authority_bytes.text();
    let mut rows = authority_trace.lines();
    assert_eq!(
        rows.next().unwrap(),
        r#"{"kind":"capture","schemaVersion":1,"runId":11,"sessionId":22,"process":31,"role":"authority"}"#
    );
    let start = rows.next().unwrap();
    let stalled = rows.next().unwrap();
    let recovered = rows.next().unwrap();
    assert_eq!(
        start,
        concat!(
            r#"{"kind":"tick","sequence":1,"elapsedNs":0,"tick":100,"#,
            r#""scheduled":100,"completed":100,"debt":0,"criticalWorkNs":{"value":2000000}}"#
        )
    );
    assert_eq!(
        stalled,
        concat!(
            r#"{"kind":"tick","sequence":2,"elapsedNs":1000000000,"tick":101,"#,
            r#""scheduled":160,"completed":101,"debt":59,"criticalWorkNs":{"value":1000000000}}"#
        )
    );
    assert_eq!(
        recovered,
        concat!(
            r#"{"kind":"tick","sequence":3,"elapsedNs":1100000000,"tick":166,"#,
            r#""scheduled":166,"completed":166,"debt":0,"criticalWorkNs":{"value":2000000}}"#
        )
    );
    assert_eq!(
        rows.next().unwrap(),
        r#"{"kind":"end","attempted":3,"written":3,"droppedRecords":0}"#
    );
    assert_eq!(rows.next(), None);

    reconcile_ticks(start, stalled, 60);
    reconcile_ticks(stalled, recovered, 6);
    let client_trace = client_bytes.text();
    assert_eq!(
        client_trace.lines().collect::<Vec<_>>(),
        [
            r#"{"kind":"capture","schemaVersion":1,"runId":11,"sessionId":22,"process":32,"role":"client"}"#,
            concat!(
                r#"{"kind":"frame","sequence":1,"elapsedNs":1000000000,"frame":301,"epoch":8,"confirmedTick":101,"#,
                r#""appIntervalNs":{"value":1000000000},"cpuTimeNs":{"value":3000000},"#,
                r#""inputSampleNs":{"unavailable":"notSampled"},"renderExtent":{"value":[1280,720]},"#,
                r#""outputExtent":{"value":[1280,720]},"qualityProfile":{"value":2},"#,
                r#""presentIntervalNs":{"unavailable":"unsupported"},"gpuTimeNs":{"unavailable":"unsupported"},"#,
                r#""displayMillihz":{"unavailable":"notSampled"},"inputToVisibleNs":{"unavailable":"notSampled"}}"#
            ),
            r#"{"kind":"end","attempted":1,"written":1,"droppedRecords":0}"#,
        ]
    );
}
