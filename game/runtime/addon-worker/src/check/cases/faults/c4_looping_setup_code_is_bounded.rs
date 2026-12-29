#[test]
fn c4_looping_setup_code_is_bounded() {
    let mut runtime = Runtime::new().unwrap();
    runtime.budgets.setup.epochs = FAR_DEADLINE;
    let with = |start: &str, buffer: &str| {
        let functions = format!(
            r#"(func $start {start})
            (start $start)
            (func (export "wreck_buffer") (result i32) {buffer} i32.const 1024)
            (func (export "wreck_exchange") (param i32) (result i32) i32.const 0)"#
        );
        direct("", PAGE_MEMORY, &functions)
    };
    let spin = "(loop $again (br $again))";
    let ran_out = |name| {
        Some(OpenError::Call {
            name,
            fault: Fault::Trap(Trap::OutOfFuel),
        })
    };
    assert_eq!(refusal(&runtime, &with("", "")), None);
    assert_eq!(refusal(&runtime, &with(spin, "")), ran_out("instantiate"));
    assert_eq!(refusal(&runtime, &with("", spin)), ran_out("wreck_buffer"));
}
