#[test]
fn stream_publication_keeps_the_original_open_snapshot() {
    let capture = CaptureDir::create();
    let target = capture.0.join("streams.json");
    let first = r#"{"sequence":1,"final":false}"#;
    let next = r#"{"sequence":2,"final":false}"#;
    crate::record(&capture.0, "streams.json", first).unwrap();
    let mut held_reader = File::open(&target).unwrap();

    replace_snapshot(&capture.0, next).unwrap();

    assert_eq!(fs::read_to_string(&target).unwrap(), format!("{next}\n"));
    let mut held_snapshot = String::new();
    held_reader.read_to_string(&mut held_snapshot).unwrap();
    assert_eq!(held_snapshot, format!("{first}\n"));
    assert!(!capture.0.join(".streams.pending").exists());
}
