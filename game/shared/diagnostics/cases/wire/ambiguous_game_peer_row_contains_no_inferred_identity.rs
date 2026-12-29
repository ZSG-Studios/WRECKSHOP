#[test]
fn ambiguous_game_peer_row_contains_no_inferred_identity() {
    let record = Record {
        #[cfg(all(windows, debug_assertions))]
        h11_qpc: None,
        sequence: 2,
        elapsed: Duration::ZERO,
        sample: Sample::GamePeerAmbiguous,
    };
    assert_eq!(
        encode_test_sample(&record),
        "{\"kind\":\"gamePeerAmbiguous\",\"sequence\":2,\"elapsedNs\":0}\n"
    );
}
