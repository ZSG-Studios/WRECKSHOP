#[test]
fn worker_trace_short_write_leaves_no_suffix_or_footer() {
    let mut sink = Sink {
        short: true,
        ..Sink::default()
    };
    let error = write_records(&mut sink, 7, 8, [completion(None), finish(1)]).unwrap_err();
    assert_eq!(error.kind(), io::ErrorKind::WriteZero);
    assert_eq!(sink.writes.len(), 1);
    assert!(!sink.writes[0].ends_with(b"\n"));
    assert!(!sink.flushed);
}
