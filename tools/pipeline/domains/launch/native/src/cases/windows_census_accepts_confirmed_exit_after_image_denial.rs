#[test]
fn windows_census_accepts_confirmed_exit_after_image_denial() {
    assert_eq!(complete_process_count(0, 2).unwrap(), 0);
    assert_eq!(complete_process_count((2 << 32) | 2, 2).unwrap(), 2);

    for code in [5, 87] {
        let census = census_after_image_error(io::Error::from_raw_os_error(code), 2, || Ok((3, 0)))
            .expect("the same job proves all processes exited before cleanup");
        assert_eq!(census.started, 3);
        assert!(census.complete && census.remaining.is_empty());

        for unavailable_pid in [10, 11] {
            let census = crate::platform::census_members(
                &[10, 11],
                2,
                |pid| {
                    if pid == unavailable_pid {
                        Err(io::Error::from_raw_os_error(code))
                    } else {
                        Ok("already-observed".into())
                    }
                },
                || Ok((2, 0)),
            ).expect("either lookup can recover with a fresh empty census");
            assert_eq!(census.started, 2);
            assert!(census.complete && census.remaining.is_empty());
        }
    }
}
