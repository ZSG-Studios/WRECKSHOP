#[test]
fn observation_failure_does_not_substitute_a_stop_error_for_the_first_error() {
    let first = io::Error::from_raw_os_error(5);
    let stop_error = io::Error::from_raw_os_error(32);
    let receipt = observation_failure_record(41, &first, &Err(stop_error), true, true, CAPTURE);

    assert_eq!(receipt,
        r#"{"schema":1,"pid":41,"cleanup_failed":true,"os_error":5,"capture_status":{"pid":41,"capture":"owned"},"stop_succeeded":false,"drained":true}"#,
    );
}
