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

include!("cases/unwind/guest_stack_overflow_stops_its_guest_and_the_peer_answers.rs");

include!("cases/unwind/control_the_stack_limit_decides_where_recursion_stops.rs");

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

include!("cases/unwind/host_panic_is_caught_and_the_peer_answers.rs");

include!("cases/unwind/control_an_uncaught_host_panic_ends_its_thread.rs");
