#[test]
fn partial_nested_brace_and_duplicate_key_refuse() {
    assert_invalid_object(br#"{"snapshot":{"bodyId":1}"#);
    assert_invalid_object(br#"{"tick":1,"tick":2}"#);
}
