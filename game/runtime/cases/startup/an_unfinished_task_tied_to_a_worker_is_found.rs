/// The pool itself looks idle here. Only the worker that started the task can run it.
#[test]
fn an_unfinished_task_tied_to_a_worker_is_found() {
    let _turn = only_thread_task();
    App::new().add_plugins(MinimalPlugins);
    let (first, second) = (small_pool(), small_pool());
    block_on(first.spawn(async {
        IoTaskPool::get().spawn_local(pending::<()>()).detach();
    }));
    let pools = [("first", &first), ("second", &second)];
    assert_eq!(busy(require_idle(&pools, SHORT)), [ONE_THREAD]);

    // Ends the workers, and with them their own tasks.
    drop(first);
    assert_eq!(require_idle(&[("second", &second)], TASK_LIMIT), Ok(()));
}
