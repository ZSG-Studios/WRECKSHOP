#[test]
fn windows_census_refuses_unproved_exit_after_image_denial() {
    for (header, capacity) in [(2, 2), ((1 << 32) | 2, 2), ((3 << 32) | 3, 2)] {
        assert!(complete_process_count(header, capacity).is_err());
    }

    for code in [5, 87] {
        for accounting in [Ok((3, 1)), Ok((2, 0)), Err(io::Error::from_raw_os_error(6))] {
            let refused = crate::platform::census_members(
                &[10, 11],
                3,
                |pid| {
                    if pid == 10 {
                        Ok("already-observed".into())
                    } else {
                        Err(io::Error::from_raw_os_error(code))
                    }
                },
                || accounting,
            )
                .err().expect("active, regressed, or unknown job must remain refused");
            assert_eq!(refused.raw_os_error(), Some(code));
        }
    }

    let unfamiliar = census_after_image_error(io::Error::from_raw_os_error(6), 3,
        || panic!("unexpected image errors must not reclassify through accounting"));
    assert_eq!(unfamiliar.err().expect("unexpected image error must refuse").raw_os_error(), Some(6));
}
