#[test]
fn original_script_row_retains_host_digest_and_record_sequence() {
    let record = Record {
        h11_qpc: None,
        sequence: 9,
        elapsed: Duration::ZERO,
        sample: Sample::D29ScriptLoaded {
            host_process: u64::MAX,
            sha256: [1; 32],
        },
    };
    assert_eq!(
        encode_test_sample(&record),
        format!(
            "{{\"kind\":\"gameScriptLoaded\",\"sequence\":9,\"elapsedNs\":0,\"hostProcess\":18446744073709551615,\"sha256\":\"{}\"}}\n",
            "01".repeat(32)
        )
    );
}
