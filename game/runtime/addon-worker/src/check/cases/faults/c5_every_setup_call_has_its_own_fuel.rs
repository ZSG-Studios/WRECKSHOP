#[test]
fn c5_every_setup_call_has_its_own_fuel() {
    let functions = format!(
        r#"{BUSY}
        (func $start (call $work (i32.const 250000)))
        (start $start)
        (func (export "wreck_buffer") (result i32)
            (call $work (i32.const 250000))
            (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32) (i32.const 0))"#
    );
    let wat = direct("", PAGE_MEMORY, &functions);
    let mut runtime = Runtime::new().unwrap();
    runtime.budgets.setup = limit(2_000_000, FAR_DEADLINE);
    assert_eq!(refusal(&runtime, &wat), None);
    // Control: a budget below one loop fails, so the loops do cost fuel.
    runtime.budgets.setup = limit(1_000_000, FAR_DEADLINE);
    assert_eq!(
        refusal(&runtime, &wat),
        Some(OpenError::Call {
            name: "instantiate",
            fault: Fault::Trap(Trap::OutOfFuel),
        })
    );
}
