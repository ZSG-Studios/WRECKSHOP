#[test]
fn marker_binds_original_attempt_and_preserves_trace_suffix() {
    let trace = Path::new("A.trace.jsonl");
    assert_eq!(marker_path(trace, ".ready"), Path::new("A.trace.jsonl.ready"));
    assert_eq!(marker_path(trace, ".release"), Path::new("A.trace.jsonl.release"));
    assert_eq!(
        marker_path(trace, ".connecting"),
        Path::new("A.trace.jsonl.connecting")
    );
    assert_eq!(marker_text(70, 70, "A", 72, 1234), "v1 70 70 A 1 72 1234");
    assert_eq!(marker_text(70, 70, "B", 73, 5678), "v1 70 70 B 1 73 5678");
}
