#[test]
fn e4_a_rebuilt_guest_starts_fresh() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let [a, b, faulted] = three(&runtime, &module);
    assert_eq!(runtime.live_guests(), 3);
    assert_eq!(fault(faulted, 1), Fault::Trap(Trap::UnreachableCodeReached));
    assert_eq!(runtime.live_guests(), 2);
    // Same compiled module, new generation and new memory.
    let rebuilt = accept(open(&runtime, &module), 4, 1);
    assert_eq!(runtime.live_guests(), 3);
    let a = accept(a, 3, 2);
    let b = accept(b, 3, 2);
    drop((rebuilt, a, b));
    assert_eq!(runtime.live_guests(), 0);
}
