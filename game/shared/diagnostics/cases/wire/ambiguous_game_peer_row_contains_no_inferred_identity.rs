{
    let record = Record {
        #[cfg(all(windows, debug_assertions))]
        h11_qpc: None,
        sequence: 2,
        elapsed: Duration::ZERO,
        sample: Sample::GamePeerAmbiguous,
    };
    let mut out = Vec::new();
    sample(&mut out, &record).unwrap();
    assert_eq!(
        String::from_utf8(out).unwrap(),
        "{\"kind\":\"gamePeerAmbiguous\",\"sequence\":2,\"elapsedNs\":0}\n"
    );
}
