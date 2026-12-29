#[test]
fn wrong_magic_reserved_status_and_zero_identity_refuse() {
    let selection = selection_bytes();
    assert_eq!(decode(&selection, false).unwrap().status, 0);
    check_empty_records();

    let framing = "gameplay record framing differs";
    reject_changed_byte(selection, 0, 0, framing);
    for reserved in [448, 511] {
        reject_changed_byte(selection, reserved, 1, framing);
    }
    for identity in [32, 40, 48, 56] {
        reject_changed_byte(selection, identity, 0, "zero gameplay identity");
    }
    reject_changed_byte(selection, 440, 1, "gameplay result status differs");
    check_result_statuses(selection);
}
