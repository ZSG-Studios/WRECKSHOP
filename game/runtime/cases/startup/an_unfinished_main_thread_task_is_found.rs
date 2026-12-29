#[test]
fn an_unfinished_main_thread_task_is_found() {
    let _turn = only_thread_task();
    let (first, second) = (small_pool(), small_pool());
    let pools = [("first", &first), ("second", &second)];
    let task = first.spawn_local(pending::<()>());
    assert_eq!(busy(require_idle(&pools, SHORT)), [ONE_THREAD]);

    drop(task);
    assert_eq!(require_idle(&pools, TASK_LIMIT), Ok(()));
}
