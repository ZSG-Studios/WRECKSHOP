#[test]
fn stream_publication_refuses_to_reuse_a_pending_file() {
    let capture = CaptureDir::create();
    let target = capture.0.join("streams.json");
    let pending = capture.0.join(".streams.pending");
    crate::record(&capture.0, "streams.json", "original").unwrap();
    fs::write(&pending, "prior pending").unwrap();

    let failure = replace_snapshot(&capture.0, "replacement").unwrap_err();

    assert_eq!(failure.kind(), io::ErrorKind::AlreadyExists);
    assert_eq!(fs::read_to_string(target).unwrap(), "original\n");
    assert_eq!(fs::read_to_string(pending).unwrap(), "prior pending");
}
