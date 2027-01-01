#[test]
fn capture_header_places_the_origin_on_the_system_counter() {
    for (role, process, name) in [(Role::Authority, 31, "authority"), (Role::Client, 32, "client")]
    {
        let bytes = CaptureBytes::default();
        let recorder =
            Recorder::start_writer(bytes.clone(), capture_identity(role, process)).unwrap();
        #[cfg(windows)]
        let (before, elapsed, after) = (
            h11_qpc().unwrap(),
            recorder.elapsed(),
            h11_qpc().unwrap(),
        );
        recorder.finish().unwrap();

        let output = bytes.text();
        let header = output.lines().next().unwrap();
        check_header(header, process, name).unwrap();
        #[cfg(windows)]
        {
            let hz = value(header, "hz");
            assert_eq!(hz, windows_qpc_frequency().unwrap() as u64);
            // The origin plus an elapsed time must land where QPC itself was read.
            // One count covers the rounding of Instant to whole nanoseconds.
            let counts = (elapsed.as_nanos() * u128::from(hz) / 1_000_000_000) as u64;
            let earliest = value(header, "count") + counts;
            let latest = earliest + value(header, "gap");
            assert!(earliest <= after as u64 + 1);
            assert!(latest + 1 >= before as u64);
        }
    }
}
