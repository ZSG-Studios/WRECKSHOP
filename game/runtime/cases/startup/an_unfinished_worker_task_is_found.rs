#[test]
fn an_unfinished_worker_task_is_found() {
    let (left, clean) = (small_pool(), small_pool());
    let pools = [("left", &left), ("clean", &clean)];
    let task = left.spawn(pending::<()>());
    let named = busy(require_idle(&pools, SHORT));
    assert!(named.iter().any(|name| name == "left"), "{named:?}");
    assert!(!named.iter().any(|name| name == "clean"), "{named:?}");

    drop(task);
    assert_eq!(require_idle(&pools, TASK_LIMIT), Ok(()));
}
