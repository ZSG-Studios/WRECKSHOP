#[test]
fn committed_game_peer_row_preserves_full_width_identity() {
    let record = Record {
        #[cfg(all(windows, debug_assertions))]
        h11_qpc: None,
        sequence: 1,
        elapsed: Duration::ZERO,
        sample: Sample::GamePeerConnected {
            local_entity: u64::MAX,
            local_id: u64::MAX,
        },
    };
    assert_eq!(
        encode_test_sample(&record),
        "{\"kind\":\"gamePeerConnected\",\"sequence\":1,\"elapsedNs\":0,\"localEntity\":18446744073709551615,\"localId\":18446744073709551615}\n"
    );
}
