#[test]
fn protocol_queue_ninth_attempt_does_not_drop_capture_row() {
    let (mut sink, receiver) = protocol_queue_fixture(1);
    sink.arm_protocol_queue().unwrap();

    for sequence in 1..=9 {
        let tick = 9_007_199_254_740_992 + sequence;
        assert_eq!(sink.record_with_ref(protocol_queue_refusal(tick)), Some(sequence));
        protocol_queue_assert_refusal(&protocol_queue_receive_row(&receiver), sequence, tick);
        let ledger = sink.protocol_queue.as_ref().unwrap();
        assert_eq!(ledger.rows.len() as u64, sequence.min(8));
        assert_eq!(ledger.overflow, sequence.saturating_sub(8));
    }

    let ledger = sink.protocol_queue.as_ref().unwrap();
    assert_eq!(sink.attempted, 9);
    for (index, attempt) in ledger.rows.iter().enumerate() {
        let sequence = index as u64 + 1;
        let tick = 9_007_199_254_740_992 + sequence;
        assert_eq!(attempt.sequence, sequence);
        assert_eq!(attempt.tick, tick);
        assert_eq!(attempt.evidence_id.as_ref(), protocol_queue_evidence_id(tick));
        assert!(attempt.queued);
    }
    assert!(matches!(receiver.try_recv(), Err(mpsc::TryRecvError::Empty)));
}
