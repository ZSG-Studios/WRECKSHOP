/// Control: the same growth succeeds where two pages are allowed.
#[test]
fn d2_control_growth_succeeds_under_a_two_page_limit() {
    let runtime = Runtime::new().unwrap();
    let module = compile(
        &runtime,
        r#"(module
        (memory 1 2)
        (func (export "grow") (result i32) (memory.grow (i32.const 1))))"#,
    );
    let limits = StoreLimitsBuilder::new().memory_size(2 * 65536).build();
    let mut store = Store::new(runtime.engine(), limits);
    store.limiter(|limits| limits);
    store.set_fuel(100_000).unwrap();
    store.set_epoch_deadline(FAR_DEADLINE);
    let instance = Instance::new(&mut store, &module, &[]).unwrap();
    let grow = instance
        .get_typed_func::<(), u32>(&mut store, "grow")
        .unwrap();
    assert_eq!(grow.call(&mut store, ()).unwrap(), 1);
}
