{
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
    let mut out = Vec::new();
    sample(&mut out, &record).unwrap();
    assert_eq!(
        String::from_utf8(out).unwrap(),
        "{\"kind\":\"gamePeerConnected\",\"sequence\":1,\"elapsedNs\":0,\"localEntity\":18446744073709551615,\"localId\":18446744073709551615}\n"
    );
}
