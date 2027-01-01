#[test]
fn worst_case_worker_stop_finishes_inside_the_host_wait() {
    let origin = Instant::now();
    let elapsed = Cell::new(Duration::ZERO);
    // Both stops take the longest time the supervisor allows.
    let outcome = finish_worker_shutdown(
        origin + HOST_STOP_WAIT,
        true,
        CleanupStatus::Pending,
        CleanupStatus::Pending,
        || origin + elapsed.get(),
        |wait| elapsed.set(elapsed.get() + wait),
        |_| (elapsed.get() >= crate::runtime::supervisor::STOP_BOUND).then_some(true),
    );
    assert_eq!(
        outcome,
        (CleanupStatus::InTime(true), CleanupStatus::InTime(true))
    );
}
