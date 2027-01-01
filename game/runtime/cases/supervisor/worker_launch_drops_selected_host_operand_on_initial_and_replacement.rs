#[test]
fn worker_launch_drops_selected_host_operand_on_initial_and_replacement() {
    check_worker_launch_environment(
        "worker_launch_drops_selected_host_operand_on_initial_and_replacement",
        Some(HOST_DEADLINE_SELECTION_ENV),
    );
}
