#[test]
fn d5_shared_wide_and_second_memories_are_refused() {
    let runtime = Runtime::new().unwrap();
    let mut config = Config::new();
    config
        .wasm_threads(true)
        .shared_memory(true)
        .wasm_memory64(true)
        .wasm_multi_memory(true)
        .wasm_gc(true);
    let permissive = Engine::new(&config).unwrap();
    Module::new(runtime.engine(), "(module (memory 1 1))").unwrap();
    for wat in [
        "(module (memory 1 1 shared))",
        "(module (memory i64 1 1))",
        "(module (memory 1 1) (memory 1 1))",
        // A GC type, which would give the guest a second heap.
        "(module (type (struct (field i32))))",
    ] {
        // Valid where the feature is on, so the setting is what refuses it.
        Module::new(&permissive, wat).unwrap();
        assert!(Module::new(runtime.engine(), wat).is_err(), "{wat}");
    }
}
