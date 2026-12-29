{
    let record = Record {
        h11_qpc: None,
        sequence: 9,
        elapsed: Duration::ZERO,
        sample: Sample::D29ScriptLoaded {
            host_process: u64::MAX,
            sha256: [1; 32],
        },
    };
    let mut output = Vec::new();
    sample(&mut output, &record).unwrap();
    assert_eq!(
        String::from_utf8(output).unwrap(),
        format!(
            "{{\"kind\":\"gameScriptLoaded\",\"sequence\":9,\"elapsedNs\":0,\"hostProcess\":18446744073709551615,\"sha256\":\"{}\"}}\n",
            "01".repeat(32)
        )
    );
}
