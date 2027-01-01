#[test]
fn a_load_that_outlasts_the_silence_limit_is_refused() {
    let start = |fuel, epochs| {
        let mut config = held_config();
        // The current executable is a file, so it cannot contain a worker.
        config.worker = config.worker.join("wreckshop-missing-worker");
        config.silence_timeout = SILENCE_TIMEOUT;
        config.load.fuel = fuel;
        config.load.epochs = epochs;
        Supervisor::start(config).map(|_| ()).map_err(|error| error.kind())
    };
    // An epoch is nominally 10 ms, and twice that must stay under 500 ms.
    assert_eq!(start(1, 1), Ok(()));
    assert_eq!(start(100_000, 24), Ok(()));
    for (fuel, epochs) in [(100_000, 25), (100_000, u64::MAX), (100_000, 0), (0, 10)] {
        assert_eq!(
            start(fuel, epochs),
            Err(io::ErrorKind::InvalidInput),
            "fuel {fuel}, epochs {epochs}"
        );
    }
}
