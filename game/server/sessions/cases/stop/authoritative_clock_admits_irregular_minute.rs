#[test]
fn authoritative_clock_admits_irregular_minute() {
    let mut host = open_clock();
    // Each independent group is exactly 100 ms and owes six ticks.
    for group in 1..=600 {
        for (milliseconds, nanos) in
            [(7, 7_000_000), (11, 1_333_333), (29, 13_666_666), (53, 0)]
        {
            update_clock(&mut host, milliseconds);
            assert_phase(&host, nanos);
            assert_eq!(
                host.world().resource::<Time<Virtual>>().delta(),
                Duration::from_millis(milliseconds)
            );
        }
        assert_clock(&host, group * 6, 0);
    }
    let trace = host.world().resource::<Trace>();
    assert_eq!(trace.dropped(), 0);
    assert!(trace.records().iter().map(|row| row.tick).eq(1..=3600));
}
