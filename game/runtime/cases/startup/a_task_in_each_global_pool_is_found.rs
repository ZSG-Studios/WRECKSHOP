/// Other tests use the same pools, so their work may be named as well.
#[test]
fn a_task_in_each_global_pool_is_found() {
    App::new().add_plugins(MinimalPlugins);
    let pools: [(&str, &TaskPool); 3] = [
        ("compute", ComputeTaskPool::get()),
        ("async compute", AsyncComputeTaskPool::get()),
        ("IO", IoTaskPool::get()),
    ];
    for (name, pool) in pools {
        let task = pool.spawn(pending::<()>());
        let named = busy(check_tasks(SHORT));
        assert!(named.iter().any(|pool| pool == name), "{name}: {named:?}");

        drop(task);
        assert_eq!(
            check_tasks(TASK_LIMIT),
            Ok("tasks unfinished 0\ntasks tied to one thread 0")
        );
    }
}
