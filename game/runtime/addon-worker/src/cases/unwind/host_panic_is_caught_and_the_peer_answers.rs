#[test]
fn host_panic_is_caught_and_the_peer_answers() {
    let runtime = Runtime::new().unwrap();
    let healthy = compile(&runtime, GUEST);
    let peer = accept(open(&runtime, &healthy), 3, 1);

    let dropped = Arc::new(AtomicBool::new(false));
    let linker = host(runtime.engine(), dropped.clone());
    let mut store = raw(runtime.engine(), true);
    let payload = catch_unwind(AssertUnwindSafe(|| run(&linker, &mut store)))
        .err()
        .expect("the host panic did not reach the caller");
    assert_eq!(message(&*payload), Some(PANIC));
    assert!(dropped.load(Ordering::SeqCst));
    drop(store);

    accept(peer, 3, 2);
    // The worker can still call the host from a new store.
    run(&linker, &mut raw(runtime.engine(), false)).unwrap();
}
