#[test]
fn authoritative_clock_drains_stall_with_new_arrivals() {
    let mut host = open_clock();
    update_clock(&mut host, 1000);
    assert_clock(&host, 8, 52);
    assert_phase(&host, 0);
    // These inputs add 100 ms, or six more due ticks, while servicing debt.
    for (milliseconds, completed, debt, nanos) in [
        (4, 16, 44, 4_000_000),
        (11, 24, 36, 15_000_000),
        (25, 32, 30, 6_666_666),
        (7, 40, 22, 13_666_666),
        (13, 48, 15, 10_000_000),
        (20, 56, 8, 13_333_333),
        (20, 64, 2, 0),
        (0, 66, 0, 0),
    ] {
        update_clock(&mut host, milliseconds);
        assert_clock(&host, completed, debt);
        assert_phase(&host, nanos);
    }
    let trace = host.world().resource::<Trace>();
    assert_eq!(trace.dropped(), 0);
    assert!(trace.records().iter().map(|row| row.tick).eq(1..=66));
}
