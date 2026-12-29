/// Control: with the deadline far away the same loop ends on fuel instead.
#[test]
fn c1_control_without_a_deadline_the_loop_ends_on_fuel() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let guest = warm(&mut runtime, &module, limit(100_000, FAR_DEADLINE));
    assert_eq!(fault(guest, 2), Fault::Trap(Trap::OutOfFuel));
}
