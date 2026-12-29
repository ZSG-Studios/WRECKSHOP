#[test]
fn c1_a_guest_keeps_its_deadline_after_its_runtime_is_dropped() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let guest = warm(&mut runtime, &module, limit(1 << 32, 2));
    drop(runtime);
    assert_eq!(fault(guest, 2), Fault::Trap(Trap::Interrupt));
}
