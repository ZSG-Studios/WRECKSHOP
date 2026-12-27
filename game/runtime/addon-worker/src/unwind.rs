//! A stack overflow and a host panic must stop one guest and leave the worker
//! and a peer guest working. The Windows LLVM runtime changes how these unwind,
//! so every build target has to run them.

use crate::{
    check::faults::{GUEST, PAGE_MEMORY, accept, compile, direct, fault, open},
    guest::{self, Fault, Runtime},
};
use std::{
    any::Any,
    panic::{AssertUnwindSafe, catch_unwind},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
    },
    thread,
};
use wasmtime::{Caller, Engine, Instance, Linker, Module, Result, Store, Trap};

const PANIC: &str = "host function panicked on purpose";

const RECURSION: &str = r#"
    (func $forever (result i32)
        call $forever
        i32.const 1
        i32.add)
    (func $depth (export "depth") (param i32) (result i32)
        local.get 0
        i32.eqz
        if (result i32)
            i32.const 0
        else
            local.get 0
            i32.const 1
            i32.sub
            call $depth
            i32.const 1
            i32.add
        end)"#;

const CALLS_HOST: &str = r#"(module
    (import "env" "host" (func $host))
    (func (export "run") call $host))"#;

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

/// A store outside the runtime, for the one thing it cannot offer a guest.
fn raw<T: 'static>(engine: &Engine, state: T) -> Store<T> {
    let mut store = Store::new(engine, state);
    store.set_fuel(1_000_000_000).unwrap();
    store.set_epoch_deadline(1 << 40);
    store
}

fn message(payload: &(dyn Any + Send)) -> Option<&str> {
    payload
        .downcast_ref::<String>()
        .map(String::as_str)
        .or_else(|| payload.downcast_ref::<&str>().copied())
}

struct Dropped(Arc<AtomicBool>);

impl Drop for Dropped {
    fn drop(&mut self) {
        self.0.store(true, Ordering::SeqCst);
    }
}

/// A linker whose `env.host` panics when the store says so. The flag records
/// that the host frame's destructor ran.
fn host(engine: &Engine, dropped: Arc<AtomicBool>) -> Linker<bool> {
    let mut linker = Linker::new(engine);
    linker
        .func_wrap("env", "host", move |caller: Caller<'_, bool>| {
            let _guard = Dropped(dropped.clone());
            if *caller.data() {
                panic!("{}", PANIC);
            }
        })
        .unwrap();
    linker
}

fn run(linker: &Linker<bool>, store: &mut Store<bool>) -> Result<()> {
    let module = Module::new(linker.engine(), CALLS_HOST).unwrap();
    let instance = linker.instantiate(&mut *store, &module)?;
    instance
        .get_typed_func::<(), ()>(&mut *store, "run")?
        .call(store, ())
}

#[test]
fn host_panic_is_caught_and_the_peer_answers() {
    let runtime = Runtime::new().unwrap();
    let healthy = compile(&runtime, GUEST);
    let peer = accept(open(&runtime, &healthy), 3, 1);

    let dropped = Arc::new(AtomicBool::new(false));
    let linker = host(runtime.engine(), dropped.clone());
    let mut store = raw(runtime.engine(), true);
    let payload = catch_unwind(AssertUnwindSafe(|| run(&linker, &mut store)))
        .err()
        .expect("the host panic did not reach the caller");
    assert_eq!(message(&*payload), Some(PANIC));
    assert!(dropped.load(Ordering::SeqCst));
    drop(store);

    accept(peer, 3, 2);
    // The worker can still call the host from a new store.
    run(&linker, &mut raw(runtime.engine(), false)).unwrap();
}

/// Control: with no catch around it, the same panic takes its thread down.
#[test]
fn control_an_uncaught_host_panic_ends_its_thread() {
    let runtime = Runtime::new().unwrap();
    let linker = host(runtime.engine(), Arc::default());
    let mut store = raw(runtime.engine(), true);
    let joined = thread::spawn(move || run(&linker, &mut store).is_ok()).join();
    let payload = joined.expect_err("the thread survived the panic");
    assert_eq!(message(&*payload), Some(PANIC));
}
