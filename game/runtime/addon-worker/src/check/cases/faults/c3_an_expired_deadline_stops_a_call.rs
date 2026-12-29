#[test]
fn c3_an_expired_deadline_stops_a_call() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let fresh = warm(&mut runtime, &module, limit(100_000, 100));
    accept(fresh, 3, 2);
    let expired = warm(&mut runtime, &module, limit(100_000, 0));
    assert_eq!(fault(expired, 0), Fault::Trap(Trap::Interrupt));
}
