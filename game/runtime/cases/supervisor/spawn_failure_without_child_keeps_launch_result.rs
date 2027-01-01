#[test]
fn spawn_failure_without_child_keeps_launch_result() {
    // The current executable is a file, so it cannot contain an executable.
    let missing = std::env::current_exe()
        .unwrap()
        .join("wreckshop-missing-child");
    let spawned = Command::new(missing).spawn();
    let observed_at = Instant::now();
    let error = spawned.unwrap_err();
    let kind = error.kind();
    let failure = SpawnFailure::before_child(error, observed_at);

    assert_eq!(failure.pid, None);
    assert_eq!(failure.at, observed_at);
    assert!(matches!(failure.reason, Failure::Launch(actual) if actual == kind));
}
