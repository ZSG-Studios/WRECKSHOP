#[test]
fn observation_failure_leaves_unavailable_job_accounting_absent() {
    let first = io::Error::from_raw_os_error(5);
    let receipt = observation_failure_record(41, &first, &Ok(None), true, false, CAPTURE);

    assert_eq!(receipt,
        r#"{"schema":1,"pid":41,"cleanup_failed":false,"os_error":5,"capture_status":{"pid":41,"capture":"owned"},"stop_succeeded":true,"drained":true}"#,
    );
}
