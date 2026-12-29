#[test]
fn e1_a_trap_drops_only_the_faulted_store() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let [a, b, faulted] = three(&runtime, &module);
    assert_eq!(runtime.live_guests(), 3);
    assert_eq!(fault(faulted, 1), Fault::Trap(Trap::UnreachableCodeReached));
    assert_eq!(runtime.live_guests(), 2);
    let a = accept(a, 3, 2);
    let b = accept(b, 3, 2);
    drop((a, b));
    assert_eq!(runtime.live_guests(), 0);
}
