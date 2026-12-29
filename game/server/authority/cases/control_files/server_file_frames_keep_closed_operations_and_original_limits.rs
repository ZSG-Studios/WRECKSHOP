#[test]
fn server_file_frames_keep_closed_operations_and_original_limits() {
    assert_eq!(
        request(1, 1, false, &[]).unwrap(),
        b"{\"Version\":1,\"Id\":1,\"Operation\":\"ReadRequest\",\"Index\":1,\"Bytes\":[]}\n"
    );
    assert_eq!(request(2, 10, true, &[0, 255]).unwrap(), b"{\"Version\":1,\"Id\":2,\"Operation\":\"WriteReply\",\"Index\":10,\"Bytes\":[0,255]}\n");
    for (id, index) in [(0, 1), (65, 1), (1, 0), (1, 11)] {
        assert!(request(id, index, false, &[]).is_err());
    }
    assert!(request(1, 1, false, &[1]).is_err());
    assert!(request(1, 1, true, &[0; 4097]).is_err());
}
