#[test]
fn d2_memory_cannot_grow_past_one_page() {
    let functions = r#"
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32)
            (i32.store (i32.const 1056) (memory.grow (i32.const 1)))
            (i32.store (i32.const 1060) (memory.size))
            (i32.const 48))"#;
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, &direct("", PAGE_MEMORY, functions));
    let (_, outcome) = open(&runtime, &module)
        .exchange(&request(3, 0), 48)
        .unwrap();
    assert_eq!(
        outcome,
        Outcome::Reply([48, 2, 7, 3, 1, 7, 0, 0, u32::MAX, 1, 0, 0])
    );
}
