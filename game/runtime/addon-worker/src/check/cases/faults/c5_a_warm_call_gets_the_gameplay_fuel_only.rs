#[test]
fn c5_a_warm_call_gets_the_gameplay_fuel_only() {
    let functions = format!(
        r#"{BUSY}
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32)
            (call $work (i32.const 100000))
            (i32.const 0))"#
    );
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, &direct("", PAGE_MEMORY, &functions));
    // The first exchange may use the startup allowance. The second may not.
    let (guest, outcome) = open(&runtime, &module)
        .exchange(&request(3, 0), 48)
        .unwrap();
    assert_eq!(outcome, Outcome::Declined);
    assert_eq!(fault(guest, 0), Fault::Trap(Trap::OutOfFuel));
}
