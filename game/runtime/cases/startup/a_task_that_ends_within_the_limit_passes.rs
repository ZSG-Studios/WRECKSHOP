#[test]
fn a_task_that_ends_within_the_limit_passes() {
    let pool = small_pool();
    let (release, wait) = mpsc::channel::<()>();
    pool.spawn(async move { wait.recv() }).detach();
    assert!(!pool.is_idle());

    let releaser = thread::spawn(move || {
        thread::sleep(SHORT);
        drop(release);
    });
    assert_eq!(require_idle(&[("test", &pool)], TASK_LIMIT), Ok(()));
    releaser.join().unwrap();
}
