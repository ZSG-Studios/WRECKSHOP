//! Guest faults and host panics must stop one guest and leave the worker and a
//! peer guest working. The Windows LLVM runtime changes how these unwind, so
//! every build target has to run them.

use std::{
    panic::{AssertUnwindSafe, catch_unwind},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
    },
    thread,
};
use wasmtime::{
    Caller, Config, Engine, Instance, Linker, Module, OptLevel, Result, Store, Trap, TypedFunc,
};

const FUEL: u64 = 1_000_000_000;
const PANIC: &str = "host function panicked on purpose";

/// Keeps one counter in its own memory, so each answer shows new work and kept state.
const PEER: &str = r#"(module
    (memory 1 1)
    (func (export "answer") (result i32)
        i32.const 0
        i32.const 0
        i32.load
        i32.const 1
        i32.add
        i32.store
        i32.const 0
        i32.load))"#;

const UNREACHABLE: &str = r#"(module (func (export "run") unreachable))"#;
const RETURNS: &str = r#"(module (func (export "run")))"#;

const RECURSION: &str = r#"(module
    (func $forever (export "forever") (result i32)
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
        end))"#;

const TICKING_LOOP: &str = r#"(module
    (import "env" "tick" (func $tick))
    (func (export "run")
        (loop $again
            call $tick
            br $again)))"#;

const CALLS_HOST: &str = r#"(module
    (import "env" "host" (func $host))
    (func (export "run") call $host))"#;

/// The worker's engine settings, plus the one setting under test.
fn engine(change: impl FnOnce(&mut Config)) -> Engine {
    let mut config = Config::new();
    config
        .consume_fuel(true)
        .wasm_threads(false)
        .wasm_memory64(false)
        .wasm_multi_memory(false)
        .cranelift_opt_level(OptLevel::None);
    change(&mut config);
    Engine::new(&config).unwrap()
}

fn open<T: 'static>(linker: &Linker<T>, wat: &str, state: T) -> (Store<T>, Instance) {
    let module = Module::new(linker.engine(), wat).unwrap();
    let mut store = Store::new(linker.engine(), state);
    store.set_fuel(FUEL).unwrap();
    // Ignored unless the engine interrupts by epoch.
    store.set_epoch_deadline(1);
    let instance = linker.instantiate(&mut store, &module).unwrap();
    (store, instance)
}

/// A healthy guest beside the faulted one.
struct Peer {
    store: Store<()>,
    answer: TypedFunc<(), u32>,
}

impl Peer {
    fn open(engine: &Engine) -> Self {
        let (mut store, instance) = open(&Linker::new(engine), PEER, ());
        let answer = instance.get_typed_func(&mut store, "answer").unwrap();
        Self { store, answer }
    }

    fn answer(&mut self) -> u32 {
        self.store.set_fuel(FUEL).unwrap();
        self.store.set_epoch_deadline(1);
        self.answer.call(&mut self.store, ()).unwrap()
    }
}

fn trap<T>(result: Result<T>) -> Option<Trap> {
    result.err()?.downcast_ref::<Trap>().copied()
}

fn run<T: 'static>(store: &mut Store<T>, instance: Instance) -> Result<()> {
    instance
        .get_typed_func::<(), ()>(&mut *store, "run")?
        .call(store, ())
}

#[test]
fn guest_trap_stops_its_guest_and_the_peer_answers() {
    let engine = engine(|_| {});
    let mut peer = Peer::open(&engine);
    assert_eq!(peer.answer(), 1);

    let (mut store, instance) = open(&Linker::new(&engine), UNREACHABLE, ());
    assert_eq!(
        trap(run(&mut store, instance)),
        Some(Trap::UnreachableCodeReached)
    );
    drop(store);

    assert_eq!(peer.answer(), 2);
}

/// Control: the same call on a guest without the fault reports nothing.
#[test]
fn control_a_returning_guest_reports_no_trap() {
    let engine = engine(|_| {});
    let (mut store, instance) = open(&Linker::new(&engine), RETURNS, ());
    assert_eq!(trap(run(&mut store, instance)), None);
}

#[test]
fn guest_stack_overflow_stops_its_guest_and_the_peer_answers() {
    let engine = engine(|_| {});
    let mut peer = Peer::open(&engine);
    assert_eq!(peer.answer(), 1);

    let (mut store, instance) = open(&Linker::new(&engine), RECURSION, ());
    let forever = instance
        .get_typed_func::<(), u32>(&mut store, "forever")
        .unwrap();
    assert_eq!(
        trap(forever.call(&mut store, ())),
        Some(Trap::StackOverflow)
    );
    drop(store);

    assert_eq!(peer.answer(), 2);
}

/// Control: one finite depth overflows a small stack limit and returns under a
/// large one, so the limit is what stops the guest.
#[test]
fn control_the_stack_limit_decides_where_recursion_stops() {
    let depth = |limit: usize| {
        let engine = engine(|config| {
            config.max_wasm_stack(limit);
        });
        let (mut store, instance) = open(&Linker::new(&engine), RECURSION, ());
        instance
            .get_typed_func::<u32, u32>(&mut store, "depth")
            .unwrap()
            .call(&mut store, 6_000)
    };
    assert_eq!(trap(depth(64 * 1024)), Some(Trap::StackOverflow));
    assert_eq!(depth(1024 * 1024).unwrap(), 6_000);
}

/// Runs a loop whose host call advances the epoch, with a deadline three ticks
/// away. Returns the trap and the number of host calls, then checks the peer.
fn ticking_loop(epochs: bool) -> (Option<Trap>, u32) {
    let engine = engine(|config| {
        config.epoch_interruption(epochs);
    });
    let mut peer = Peer::open(&engine);
    assert_eq!(peer.answer(), 1);

    let mut linker = Linker::new(&engine);
    linker
        .func_wrap("env", "tick", |mut caller: Caller<'_, u32>| {
            *caller.data_mut() += 1;
            caller.engine().increment_epoch();
        })
        .unwrap();
    let (mut store, instance) = open(&linker, TICKING_LOOP, 0);
    store.set_fuel(10_000).unwrap();
    store.set_epoch_deadline(3);
    let stopped = trap(run(&mut store, instance));
    let calls = *store.data();
    drop(store);

    assert_eq!(peer.answer(), 2);
    (stopped, calls)
}

#[test]
fn epoch_stop_interrupts_a_running_guest_and_the_peer_answers() {
    assert_eq!(ticking_loop(true), (Some(Trap::Interrupt), 3));
}

/// Control: without epoch interruption the same loop runs on until fuel ends it.
#[test]
fn control_without_epoch_interruption_the_loop_runs_out_of_fuel() {
    let (stopped, calls) = ticking_loop(false);
    assert_eq!(stopped, Some(Trap::OutOfFuel));
    assert!(calls > 3, "{calls}");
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

#[test]
fn host_panic_is_caught_and_the_peer_answers() {
    let engine = engine(|_| {});
    let mut peer = Peer::open(&engine);
    assert_eq!(peer.answer(), 1);

    let dropped = Arc::new(AtomicBool::new(false));
    let linker = host(&engine, dropped.clone());
    let (mut store, instance) = open(&linker, CALLS_HOST, true);
    let payload = catch_unwind(AssertUnwindSafe(|| run(&mut store, instance)))
        .err()
        .expect("the host panic did not reach the caller");
    let message = payload
        .downcast_ref::<String>()
        .map(String::as_str)
        .or_else(|| payload.downcast_ref::<&str>().copied());
    assert_eq!(message, Some(PANIC));
    assert!(dropped.load(Ordering::SeqCst));
    drop(store);

    assert_eq!(peer.answer(), 2);
    // The worker can still open the same module and call the host again.
    let (mut store, instance) = open(&linker, CALLS_HOST, false);
    run(&mut store, instance).unwrap();
}

/// Control: with no catch around it, the same panic takes its thread down.
#[test]
fn control_an_uncaught_host_panic_ends_its_thread() {
    let engine = engine(|_| {});
    let linker = host(&engine, Arc::default());
    let (mut store, instance) = open(&linker, CALLS_HOST, true);
    let joined = thread::spawn(move || run(&mut store, instance).is_ok()).join();
    assert!(joined.is_err());
}
