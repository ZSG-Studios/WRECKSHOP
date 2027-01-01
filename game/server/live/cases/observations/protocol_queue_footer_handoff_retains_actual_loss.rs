#[test]
fn protocol_queue_footer_handoff_retains_actual_loss() {
    struct RefuseFooterMember;

    impl Write for RefuseFooterMember {
        fn write(&mut self, _: &[u8]) -> io::Result<usize> {
            Err(io::ErrorKind::BrokenPipe.into())
        }

        fn flush(&mut self) -> io::Result<()> {
            Ok(())
        }
    }

    for armed in [false, true] {
        let (mut sink, receiver) = protocol_queue_fixture(1);
        if armed {
            sink.arm_protocol_queue().unwrap();
        }
        assert_eq!(sink.record_with_ref(protocol_queue_refusal(20)), Some(1));
        assert_eq!(sink.record_with_ref(protocol_queue_refusal(21)), None);
        protocol_queue_assert_refusal(&protocol_queue_receive_row(&receiver), 1, 20);

        // The channel has one free slot for End. The join target performs no I/O.
        sink.handle = Some(thread::spawn(|| -> io::Result<()> { Ok(()) }));
        sink.finish(2, false).unwrap();
        let Ok(WriterMessage::End {
            protocol_queue,
            attempted,
            updates_attempted,
            incomplete_ticks,
            worker_telemetry_drops,
            last_tick,
            stop_complete,
            ..
        }) = receiver.try_recv() else {
            panic!("expected the real finish message");
        };
        assert_eq!(attempted, 2);
        assert_eq!(updates_attempted, None);
        assert_eq!(incomplete_ticks, 0);
        assert_eq!(worker_telemetry_drops, 2);
        assert_eq!(last_tick, 0);
        assert!(!stop_complete);

        if !armed {
            assert!(protocol_queue.is_none());
            continue;
        }

        let ledger = protocol_queue.expect("selected finish retains the ledger");
        let mut footer = b"{\"kind\":\"end\"".to_vec();
        ledger.write_footer_member(&mut footer).unwrap();
        footer.push(b'}');
        let footer: serde_json::Value = serde_json::from_slice(&footer).unwrap();
        assert_eq!(footer["protocolQueue"], serde_json::json!({
            "schemaVersion": 1,
            "overflow": "0",
            "rows": [
                {"sequence": "1", "tick": "20", "evidenceId": protocol_queue_evidence_id(20), "outcome": "queued"},
                {"sequence": "2", "tick": "21", "evidenceId": protocol_queue_evidence_id(21), "outcome": "dropped"}
            ]
        }));
        let error = ledger.write_footer_member(&mut RefuseFooterMember).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::BrokenPipe);
    }
}
