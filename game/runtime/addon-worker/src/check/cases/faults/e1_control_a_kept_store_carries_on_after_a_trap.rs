/// Control: Wasmtime leaves a trapped store usable, with the failed call's
/// half-done state in it. Only the runtime dropping the store prevents that.
#[test]
fn e1_control_a_kept_store_carries_on_after_a_trap() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let mut store = Store::new(runtime.engine(), ());
    store.set_fuel(1_000_000).unwrap();
    store.set_epoch_deadline(FAR_DEADLINE);
    let instance = Instance::new(&mut store, &module, &[]).unwrap();
    let memory = instance.get_memory(&mut store, "memory").unwrap();
    let exchange: TypedFunc<u32, u32> = instance
        .get_typed_func(&mut store, "wreck_exchange")
        .unwrap();
    let mut call = |mode: u32| {
        let bytes = request(3, mode).map(u32::to_le_bytes);
        memory
            .write(&mut store, 1024, bytes.as_flattened())
            .unwrap();
        let written = exchange.call(&mut store, 48).ok();
        let mut count = [0; 4];
        memory.read(&store, 1056, &mut count).unwrap();
        (written, u32::from_le_bytes(count))
    };
    assert_eq!(call(0), (Some(48), 1));
    assert_eq!(call(1).0, None);
    // A fresh guest would answer 1. The kept store remembers the failed call.
    assert_eq!(call(0), (Some(48), 3));
}
