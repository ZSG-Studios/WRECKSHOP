#[test]
fn unavailable_origin_counter_is_not_written_as_zero() {
    for (origin, expected) in [
        (
            Metric::Measured(OriginQpc {
                count: 700,
                gap: 0,
                hz: 10_000_000,
            }),
            r#"{"value":{"count":700,"gap":0,"hz":10000000}}"#,
        ),
        (
            Metric::Unavailable(Unavailable::Unsupported),
            r#"{"unavailable":"unsupported"}"#,
        ),
        (
            Metric::Unavailable(Unavailable::NotSampled),
            r#"{"unavailable":"notSampled"}"#,
        ),
    ] {
        let mut output = Vec::new();
        wire::header(&mut output, capture_identity(Role::Client, 32), &origin).unwrap();
        assert_eq!(
            String::from_utf8(output).unwrap(),
            format!(
                "{{\"kind\":\"capture\",\"schemaVersion\":1,\"runId\":11,\"sessionId\":22,\"process\":32,\"role\":\"client\",\"originQpc\":{expected}}}\n"
            )
        );
    }
}
