#[test]
fn server_file_responses_require_exact_ready_id_and_complete_bytes() {
    assert!(
        response(
            b"{\"Version\":1,\"Id\":0,\"Status\":\"ready\",\"Bytes\":[]}",
            0,
            true
        )
        .unwrap()
        .is_empty()
    );
    let good = b"{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[0,65,255]}";
    assert_eq!(response(good, 1, false).unwrap(), [0, 65, 255]);
    assert!(response(good, 2, false).is_err());
    for bad in [
        "{\"Version\":1,\"Id\":1,\"Status\":\"refused\",\"Bytes\":[]}",
        "{\"Version\":1,\"Id\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[]}",
        "{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[256]}",
        "{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[01]}",
        "{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[0,]}",
        "{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[],\"Path\":\"x\"}",
    ] {
        assert!(response(bad.as_bytes(), 1, false).is_err());
    }
}
