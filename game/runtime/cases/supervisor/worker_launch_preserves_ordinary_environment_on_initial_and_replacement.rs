#[test]
fn worker_launch_preserves_ordinary_environment_on_initial_and_replacement() {
    check_worker_launch_environment(
        "worker_launch_preserves_ordinary_environment_on_initial_and_replacement",
        None,
    );
}
