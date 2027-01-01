#[test]
fn windows_census_accepts_confirmed_exit_after_image_denial() {
    assert_eq!(complete_process_count(0, 2).unwrap(), 0);
    assert_eq!(complete_process_count((2 << 32) | 2, 2).unwrap(), 2);

    for code in [5, 87] {
        let census = census_after_image_error(io::Error::from_raw_os_error(code), 2, || Ok((3, 0)))
            .expect("the same job proves all processes exited before cleanup");
        assert_eq!(census.started, 3);
        assert!(census.complete && census.remaining.is_empty());
    }
}
