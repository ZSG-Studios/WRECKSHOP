#[test]
fn protocol_queue_arm_preserves_ordinary_rows() {
    let (mut ordinary, ordinary_rx) = protocol_queue_fixture(2);
    let (mut selected, selected_rx) = protocol_queue_fixture(2);
    selected.arm_protocol_queue().unwrap();

    for sink in [&mut ordinary, &mut selected] {
        assert_eq!(sink.record_with_ref(Observation::WorkerDisabled), Some(1));
        assert_eq!(sink.record_with_ref(protocol_queue_refusal(7)), Some(2));
    }
    for (receiver, label) in [(&ordinary_rx, "ordinary"), (&selected_rx, "selected")] {
        let ordinary_row = protocol_queue_receive_row(receiver);
        assert_eq!(ordinary_row.sequence, 1, "{label}");
        assert!(matches!(ordinary_row.observation, Observation::WorkerDisabled), "{label}");
        let refusal = protocol_queue_receive_row(receiver);
        protocol_queue_assert_refusal(&refusal, 2, 7);
    }

    assert!(ordinary.protocol_queue.is_none());
    assert!(selected.arm_protocol_queue().is_err());
    let ledger = selected.protocol_queue.as_ref().expect("retained first arm");
    assert_eq!(ledger.rows.len(), 1);
    assert_eq!(ledger.rows[0].sequence, 2);
    assert!(ledger.rows[0].queued);
    assert_eq!(ledger.overflow, 0);

    // An attempted enqueue is already too late, even when no row was delivered.
    let (mut late, late_rx) = protocol_queue_fixture(0);
    assert_eq!(late.record_with_ref(protocol_queue_refusal(8)), None);
    assert!(matches!(late_rx.try_recv(), Err(mpsc::TryRecvError::Empty)));
    assert_eq!(late.attempted, 1);
    assert!(late.arm_protocol_queue().is_err());
    assert!(late.protocol_queue.is_none());
}
