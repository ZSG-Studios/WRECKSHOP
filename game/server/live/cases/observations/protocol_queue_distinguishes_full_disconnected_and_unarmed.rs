#[test]
fn protocol_queue_distinguishes_full_disconnected_and_unarmed() {
    let (mut selected, receiver) = protocol_queue_fixture(1);
    selected.arm_protocol_queue().unwrap();
    assert_eq!(selected.record_with_ref(protocol_queue_refusal(10)), Some(1));
    assert_eq!(selected.record_with_ref(protocol_queue_refusal(11)), None);
    protocol_queue_assert_refusal(&protocol_queue_receive_row(&receiver), 1, 10);
    assert!(matches!(receiver.try_recv(), Err(mpsc::TryRecvError::Empty)));
    assert_eq!(selected.record_with_ref(protocol_queue_refusal(12)), Some(3));
    protocol_queue_assert_refusal(&protocol_queue_receive_row(&receiver), 3, 12);

    drop(receiver);
    assert_eq!(selected.record_with_ref(protocol_queue_refusal(13)), None);
    assert_eq!(selected.attempted, 4);
    let ledger = selected.protocol_queue.as_ref().unwrap();
    assert_eq!(ledger.overflow, 0);
    assert_eq!(ledger.rows.len(), 4);
    for (index, (attempt, queued)) in ledger
        .rows
        .iter()
        .zip([true, false, true, false])
        .enumerate()
    {
        assert_eq!(attempt.sequence, index as u64 + 1);
        assert_eq!(attempt.tick, index as u64 + 10);
        assert_eq!(attempt.evidence_id.as_ref(), protocol_queue_evidence_id(attempt.tick));
        assert_eq!(attempt.queued, queued);
    }

    let (mut unarmed, ordinary_rx) = protocol_queue_fixture(1);
    assert_eq!(unarmed.record_with_ref(protocol_queue_refusal(14)), Some(1));
    assert_eq!(unarmed.record_with_ref(protocol_queue_refusal(15)), None);
    protocol_queue_assert_refusal(&protocol_queue_receive_row(&ordinary_rx), 1, 14);
    drop(ordinary_rx);
    assert_eq!(unarmed.record_with_ref(protocol_queue_refusal(16)), None);
    assert_eq!(unarmed.attempted, 3);
    assert!(unarmed.protocol_queue.is_none());
}
