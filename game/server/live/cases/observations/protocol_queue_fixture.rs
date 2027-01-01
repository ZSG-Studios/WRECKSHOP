fn protocol_queue_fixture(capacity: usize) -> (Sink, Receiver<WriterMessage>) {
    let (sender, receiver) = mpsc::sync_channel(capacity);
    let sink = Sink {
        origin: Instant::now(),
        identity: CaptureIdentity {
            run_id: 1,
            session_id: 2,
            process: 3,
            role: crate::shared::diagnostics::Role::Authority,
        },
        full_display: None,
        full_display_armed: None,
        sender,
        handle: None,
        protocol_queue: None,
        attempted: 0,
        updates_attempted: None,
        collect_refs: BTreeMap::new(),
        last_collect_ordinal: 0,
        #[cfg(debug_assertions)]
        boot: None,
        incomplete_ticks: 0,
        last_tick: 0,
    };
    (sink, receiver)
}

fn protocol_queue_evidence_id(number: u64) -> String {
    format!("issue-{number:032x}")
}

fn protocol_queue_refusal(number: u64) -> Observation {
    let id = protocol_queue_evidence_id(number);
    let fact = super::AuthorityFact::protocol_refused(number, &id, [1; 32], [2; 32])
        .expect("synthetic authored refusal");
    let super::AuthorityFact::ProtocolRefused(refusal) = fact else {
        panic!("expected a ProtocolRefused fact");
    };
    Observation::ProtocolRefused(refusal)
}

fn protocol_queue_receive_row(receiver: &Receiver<WriterMessage>) -> Sequenced {
    let WriterMessage::Row(row) = receiver.try_recv().expect("accepted observation row") else {
        panic!("expected an observation row");
    };
    row
}

fn protocol_queue_assert_refusal(row: &Sequenced, sequence: u64, number: u64) {
    let Observation::ProtocolRefused(refusal) = &row.observation else {
        panic!("expected an authored refusal");
    };
    assert_eq!(row.sequence, sequence);
    assert_eq!(refusal.tick, number);
    assert_eq!(refusal.evidence_id.as_ref(), protocol_queue_evidence_id(number));
}
