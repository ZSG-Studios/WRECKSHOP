#[test]
fn cleanup_respects_single_deadline_and_keeps_late_results_separate() {
    let start = Instant::now();
    let deadline = start + Duration::from_millis(500);
    let clock = Cell::new(start + Duration::from_millis(499));
    let mut polls = Vec::new();
    let result = finish_worker_shutdown(
        deadline,
        true,
        CleanupStatus::Pending,
        CleanupStatus::Pending,
        || clock.get(),
        |wait| {
            assert_eq!(wait, Duration::from_millis(1));
            clock.set(deadline + Duration::from_millis(1));
        },
        |restoration| {
            polls.push(restoration);
            if restoration {
                (clock.get() > deadline).then_some(true)
            } else {
                Some(true)
            }
        },
    );
    assert_eq!(polls, [false, true]);
    assert_eq!(
        result,
        (CleanupStatus::InTime(true), CleanupStatus::Pending)
    );
    assert_eq!(result.1.in_time(), None);

    clock.set(start + Duration::from_millis(499));
    let result = finish_worker_shutdown(
        deadline,
        true,
        CleanupStatus::Pending,
        CleanupStatus::Pending,
        || clock.get(),
        |_| panic!("a terminal pair must not sleep"),
        |restoration| {
            if restoration {
                clock.set(deadline);
                Some(true)
            } else {
                Some(false)
            }
        },
    );
    assert_eq!(
        result,
        (CleanupStatus::InTime(false), CleanupStatus::Late(true))
    );
    assert_eq!(result.0.in_time(), Some(false));
    assert_eq!(result.1.in_time(), None);
}
