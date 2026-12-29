#[test]
fn c1_an_epoch_deadline_stops_a_looping_guest() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let guest = warm(&mut runtime, &module, limit(1 << 32, 2));
    assert_eq!(fault(guest, 2), Fault::Trap(Trap::Interrupt));
}
