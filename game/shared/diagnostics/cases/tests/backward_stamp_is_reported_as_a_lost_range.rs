#[test]
fn backward_stamp_is_reported_as_a_lost_range() {
    let bytes = CaptureBytes::default();
    let mut recorder =
        Recorder::start_writer(bytes.clone(), capture_identity(Role::Authority, 31)).unwrap();

    for (tick, elapsed_ms, expected) in [
        (100, 10, RecordStatus::Queued),
        (101, 9, RecordStatus::Dropped),
        // The refused stamp does not move the limit, and an equal stamp is in order.
        (102, 10, RecordStatus::Queued),
    ] {
        assert_eq!(
            recorder.record_at(
                tick_sample(tick, tick, tick, 0, 1),
                Duration::from_millis(elapsed_ms)
            ),
            expected
        );
    }
    recorder.finish().unwrap();

    let output = bytes.text();
    let rows: Vec<_> = output.lines().skip(1).collect();
    assert_eq!(rows.len(), 4);
    assert_eq!((value(rows[0], "sequence"), value(rows[0], "tick")), (1, 100));
    assert_eq!(rows[1], r#"{"kind":"gap","firstSequence":2,"lastSequence":2}"#);
    assert_eq!((value(rows[2], "sequence"), value(rows[2], "tick")), (3, 102));
    assert_eq!(
        rows[3],
        r#"{"kind":"end","attempted":3,"written":2,"droppedRecords":1}"#
    );
}
