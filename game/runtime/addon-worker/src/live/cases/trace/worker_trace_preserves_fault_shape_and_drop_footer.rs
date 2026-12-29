#[test]
fn worker_trace_preserves_fault_shape_and_drop_footer() {
    let mut sink = Sink::default();
    write_records(&mut sink, 7, 8, [completion(None), finish(2)]).unwrap();
    assert_eq!(sink.writes, [
        b"{\"schemaVersion\":1,\"kind\":\"worker_completion\",\"incarnation\":7,\"pid\":8,\"sequence\":1,\"requestId\":\"2\",\"requestTick\":3,\"outcome\":\"refused\"}\n".to_vec(),
        b"{\"schemaVersion\":1,\"kind\":\"worker_footer\",\"incarnation\":7,\"pid\":8,\"attemptedRecords\":2,\"writtenRecords\":1,\"droppedRecords\":1,\"complete\":false}\n".to_vec(),
    ]);
}
