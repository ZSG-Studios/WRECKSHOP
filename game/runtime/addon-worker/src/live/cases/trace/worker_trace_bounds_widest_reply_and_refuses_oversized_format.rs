#[test]
fn worker_trace_bounds_widest_reply_and_refuses_oversized_format() {
    let mut sink = Sink::default();
    write_records(
        &mut sink,
        u64::MAX,
        u32::MAX,
        [Message::Completion {
            sequence: u64::MAX,
            request: u64::MAX,
            tick: u64::MAX,
            outcome: "reply",
            reply: Some(ReplyObservation {
                instance: u64::MAX,
                loaded_digest: [0xff; 32],
                request_x_mm: i32::MIN,
                request_contact: u32::MAX,
                direction: i32::MIN,
                steps: u32::MAX,
                hits: u32::MAX,
                contact_ack: u32::MAX,
            }),
        }],
    )
    .unwrap();
    assert_eq!(sink.writes.len(), 1);
    assert!(sink.writes[0].len() <= MAX_RECORD_BYTES);
    assert!(sink.writes[0].ends_with(b"}\n"));
    assert_eq!(
        emit_record(&mut sink, |record| record
            .write_all(&[b'x'; MAX_RECORD_BYTES + 1]))
        .unwrap_err()
        .kind(),
        io::ErrorKind::WriteZero
    );
    assert_eq!(sink.writes.len(), 1);
}
