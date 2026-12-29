#[test]
fn guest_stack_overflow_stops_its_guest_and_the_peer_answers() {
    let runtime = Runtime::new().unwrap();
    let healthy = compile(&runtime, GUEST);
    let peer = accept(open(&runtime, &healthy), 3, 1);

    let functions = r#"
        (func $forever (result i32) call $forever i32.const 1 i32.add)
        (func (export "wreck_buffer") (result i32) i32.const 1024)
        (func (export "wreck_exchange") (param i32) (result i32) call $forever)"#;
    let recursing = compile(&runtime, &direct("", PAGE_MEMORY, functions));
    let faulted = open(&runtime, &recursing);
    assert_eq!(fault(faulted, 0), Fault::Trap(Trap::StackOverflow));
    assert_eq!(runtime.live_guests(), 1);

    accept(peer, 3, 2);
}
