#[test]
fn worker_trace_writes_each_exact_row_in_one_call() {
    let (queue, records) = sync_channel(1);
    let (report, result) = std::sync::mpsc::channel();
    let writer = thread::spawn(move || {
        let mut sink = Sink::default();
        write_records(&mut sink, 7, 8, records).unwrap();
        report.send(sink).unwrap();
    });
    let mut trace = Trace {
        queue,
        writer,
        attempted: 0,
    };
    let envelope = Envelope {
        incarnation: 7,
        instance: 1,
        owner: 1,
        generation: 1,
        request: 2,
        session: 1,
        tick: 3,
    };
    let request = [48, 2, 1, 1, 2, 7, (-120_i32) as u32, 0, 1, 3, 2, 0];
    let response = Frame::Reply {
        envelope,
        record: [48, 2, 1, 1, 2, 1, (-1_i32) as u32, 0, 4, 2, 0, 0],
    };
    trace.completion(envelope, &request, &response, [0xab; 32]);
    trace.finish(true);
    let sink = result.recv().unwrap();
    assert_eq!(sink.writes, [
        b"{\"schemaVersion\":1,\"kind\":\"worker_completion\",\"incarnation\":7,\"pid\":8,\"sequence\":1,\"requestId\":\"2\",\"requestTick\":3,\"outcome\":\"reply\",\"direction\":-1,\"steps\":4,\"hits\":2,\"contactAck\":0,\"requestXmm\":-120,\"requestContact\":1,\"instanceId\":\"1\",\"loadedModuleSha256\":\"abababababababababababababababababababababababababababababababab\"}\n".to_vec(),
        b"{\"schemaVersion\":1,\"kind\":\"worker_footer\",\"incarnation\":7,\"pid\":8,\"attemptedRecords\":1,\"writtenRecords\":1,\"droppedRecords\":0,\"complete\":true}\n".to_vec(),
    ]);
    assert!(sink.flushed);
}
