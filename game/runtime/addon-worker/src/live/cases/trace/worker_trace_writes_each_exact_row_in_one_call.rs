#[test]
fn worker_trace_writes_each_exact_row_in_one_call() {
    let reply = ReplyObservation {
        request_x_mm: -120,
        request_contact: 1,
        direction: -1,
        steps: 4,
        hits: 2,
        contact_ack: 0,
    };
    let mut sink = Sink::default();
    write_records(&mut sink, 7, 8, [completion(Some(reply)), finish(1)]).unwrap();
    assert_eq!(sink.writes, [
        b"{\"schemaVersion\":1,\"kind\":\"worker_completion\",\"incarnation\":7,\"pid\":8,\"sequence\":1,\"requestId\":\"2\",\"requestTick\":3,\"outcome\":\"reply\",\"direction\":-1,\"steps\":4,\"hits\":2,\"contactAck\":0,\"requestXmm\":-120,\"requestContact\":1}\n".to_vec(),
        b"{\"schemaVersion\":1,\"kind\":\"worker_footer\",\"incarnation\":7,\"pid\":8,\"attemptedRecords\":1,\"writtenRecords\":1,\"droppedRecords\":0,\"complete\":true}\n".to_vec(),
    ]);
    assert!(sink.flushed);
}
