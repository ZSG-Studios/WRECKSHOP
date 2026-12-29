/// Control: one finite depth overflows a small stack limit and returns under a
/// large one, so the limit is what stops the guest.
#[test]
fn control_the_stack_limit_decides_where_recursion_stops() {
    let depth = |limit: usize| -> Result<u32> {
        let mut config = guest::config();
        config.max_wasm_stack(limit);
        let engine = Engine::new(&config).unwrap();
        let module = Module::new(&engine, format!("(module {RECURSION})")).unwrap();
        let mut store = raw(&engine, ());
        let instance = Instance::new(&mut store, &module, &[]).unwrap();
        let depth = instance.get_typed_func::<u32, u32>(&mut store, "depth")?;
        depth.call(&mut store, 6_000)
    };
    let small = depth(64 * 1024).unwrap_err();
    assert_eq!(small.downcast_ref::<Trap>(), Some(&Trap::StackOverflow));
    assert_eq!(depth(1024 * 1024).unwrap(), 6_000);
}
