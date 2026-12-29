#[test]
fn e2_fuel_and_deadline_faults_drop_only_their_store() {
    for (budget, trap) in [
        (limit(0, 100), Trap::OutOfFuel),
        (limit(100_000, 0), Trap::Interrupt),
    ] {
        let mut runtime = Runtime::new().unwrap();
        let module = compile(&runtime, GUEST);
        let a = accept(open(&runtime, &module), 3, 1);
        let b = accept(open(&runtime, &module), 3, 1);
        let faulted = warm(&mut runtime, &module, budget);
        assert_eq!(fault(faulted, 0), Fault::Trap(trap));
        assert_eq!(runtime.live_guests(), 2);
        accept(a, 3, 2);
        accept(b, 3, 2);
    }
}
