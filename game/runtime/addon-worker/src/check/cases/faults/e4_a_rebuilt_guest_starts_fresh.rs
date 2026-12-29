#[test]
fn e4_a_rebuilt_guest_starts_fresh() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let [a, b, faulted] = three(&runtime, &module);
    assert_eq!(fault(faulted, 1), Fault::Trap(Trap::UnreachableCodeReached));
    // Same compiled module, new generation and new memory.
    accept(open(&runtime, &module), 4, 1);
    accept(a, 3, 2);
    accept(b, 3, 2);
}
