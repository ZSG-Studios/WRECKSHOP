#[test]
fn server_file_streams_reject_partial_oversized_and_invalid_frames() {
    assert_eq!(
        read_frame(&mut &b"one\ntwo\n"[..]).unwrap().unwrap(),
        b"one"
    );
    assert!(read_frame(&mut &b"partial"[..]).is_err());
    assert!(read_frame(&mut &vec![b'a'; FRAME_LIMIT + 1][..]).is_err());
    assert!(read_frame(&mut &b""[..]).unwrap().is_none());
    assert!(response(&[255], 1, false).is_err());
    assert!(remaining(Instant::now() - Duration::from_secs(1)).is_err());
}
