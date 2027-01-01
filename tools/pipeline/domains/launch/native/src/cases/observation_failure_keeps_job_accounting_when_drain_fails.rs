#[cfg(target_os = "windows")]
#[test]
fn observation_failure_keeps_job_accounting_when_drain_fails() {
    let first = io::Error::from_raw_os_error(5);
    let receipt = observation_failure_record(41, &first, &Ok(Some(3)), false, true, CAPTURE);

    assert_eq!(receipt, concat!(
        r#"{"schema":1,"pid":41,"cleanup_failed":true,"os_error":5,"capture_status":{"pid":41,"capture":"owned"},"stop_succeeded":true,"drained":false,"#,
        r#""post_stop_job_empty":true,"post_stop_started":3}"#,
    ));
}
