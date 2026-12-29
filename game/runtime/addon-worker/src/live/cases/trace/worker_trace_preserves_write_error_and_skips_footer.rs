#[test]
fn worker_trace_preserves_write_error_and_skips_footer() {
    let mut sink = Sink {
        error: true,
        ..Sink::default()
    };
    let error = write_records(&mut sink, 7, 8, [completion(None), finish(1)]).unwrap_err();
    assert_eq!(error.kind(), io::ErrorKind::BrokenPipe);
    assert!(sink.writes.is_empty());
    assert!(!sink.flushed);
}
