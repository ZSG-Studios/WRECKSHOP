/// Dropping a task's values can still do work, so the task must count until then.
#[test]
fn a_task_cancelled_before_it_ran_counts_until_its_values_drop() {
    struct CountOnDrop(mpsc::Sender<usize>);
    impl Drop for CountOnDrop {
        fn drop(&mut self) {
            self.0.send(TaskPool::thread_tasks()).unwrap();
        }
    }

    let _turn = only_thread_task();
    let pool = small_pool();
    let pools = [("test", &pool)];
    let (sender, counts) = mpsc::channel();
    // A system of another test may hide one early drop, but not all of these.
    for _ in 0..100 {
        let value = CountOnDrop(sender.clone());
        // A task that did run would send an extra 0.
        drop(pool.spawn_local(async move { value.0.send(0).unwrap() }));
        run_local_tasks(&pools, Instant::now() + TASK_LIMIT);
    }
    drop(sender);
    let counts: Vec<_> = counts.iter().collect();
    assert_eq!(counts.len(), 100);
    assert!(counts.iter().all(|count| *count > 0), "{counts:?}");
    assert_eq!(require_idle(&pools, TASK_LIMIT), Ok(()));
}
