/// Control: with no catch around it, the same panic takes its thread down.
#[test]
fn control_an_uncaught_host_panic_ends_its_thread() {
    let runtime = Runtime::new().unwrap();
    let linker = host(runtime.engine(), Arc::default());
    let mut store = raw(runtime.engine(), true);
    let joined = thread::spawn(move || run(&linker, &mut store).is_ok()).join();
    let payload = joined.expect_err("the thread survived the panic");
    assert_eq!(message(&*payload), Some(PANIC));
}
