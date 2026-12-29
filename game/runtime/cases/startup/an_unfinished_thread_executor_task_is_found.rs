/// Systems tied to the main thread take this path.
#[test]
fn an_unfinished_thread_executor_task_is_found() {
    let _turn = only_thread_task();
    let pool = small_pool();
    let executor = TaskPool::get_thread_executor();
    let task = executor.spawn(pending::<()>());
    assert_eq!(busy(require_idle(&[("test", &pool)], SHORT)), [ONE_THREAD]);

    drop(task);
    // Nothing else runs this executor, so finish the cancellation here.
    assert!(executor.ticker().unwrap().try_tick());
    assert_eq!(require_idle(&[("test", &pool)], TASK_LIMIT), Ok(()));
}
