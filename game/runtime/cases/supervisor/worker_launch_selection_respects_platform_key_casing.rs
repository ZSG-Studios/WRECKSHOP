#[test]
fn worker_launch_selection_respects_platform_key_casing() {
    check_worker_launch_environment(
        "worker_launch_selection_respects_platform_key_casing",
        Some(LAUNCH_ENV_MIXED),
    );
}
