#[test]
fn c2_zero_fuel_stops_a_warm_call() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let fed = warm(&mut runtime, &module, limit(100_000, 100));
    accept(fed, 3, 2);
    let starved = warm(&mut runtime, &module, limit(0, 100));
    assert_eq!(fault(starved, 0), Fault::Trap(Trap::OutOfFuel));
}
