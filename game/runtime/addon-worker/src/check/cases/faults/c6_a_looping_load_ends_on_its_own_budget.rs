#[test]
fn c6_a_looping_load_ends_on_its_own_budget() {
    let mut runtime = Runtime::new().unwrap();
    runtime.budgets.setup.epochs = FAR_DEADLINE;
    assert_eq!(script_refusal(&runtime, &script("", "i32.const 1")), None);
    let spinning = script("", "(loop $again (br $again)) i32.const 1");
    assert_eq!(
        script_refusal(&runtime, &spinning),
        Some(OpenError::Call {
            name: "wreck_load",
            fault: Fault::Trap(Trap::OutOfFuel),
        })
    );
}
