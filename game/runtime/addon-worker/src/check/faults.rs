//! Broken and hostile guests against the real runtime: deadlines and fuel (C),
//! memory and admission (D) and recovery beside healthy peers (E).

use crate::{
    bindings::Record,
    guest::{AdmissionError, Budget, Fault, Guest, OpenError, Outcome, Profile, Runtime},
};
use wasmtime::{Config, Engine, Instance, Module, Store, StoreLimitsBuilder, Trap, TypedFunc};

/// A direct guest whose behaviour is chosen by the request's last word. It
/// counts every call before acting, so a fault leaves half-done state behind.
/// The count is in memory at 2048, outside the buffer that the host rewrites.
/// An accepted reply echoes the request with the count in word 8.
pub(crate) const GUEST: &str = r#"(module
    (memory (export "memory") 1 1)
    (func $mode (param $wanted i32) (result i32)
        (i32.eq (i32.load (i32.const 1068)) (local.get $wanted)))
    (func (export "wreck_buffer") (result i32) (i32.const 1024))
    (func (export "wreck_exchange") (param i32) (result i32)
        (i32.store (i32.const 2048) (i32.add (i32.load (i32.const 2048)) (i32.const 1)))
        (if (call $mode (i32.const 1)) (then unreachable))
        (if (call $mode (i32.const 2)) (then (loop $again (br $again))))
        (if (call $mode (i32.const 3)) (then (return (i32.const 0))))
        (if (call $mode (i32.const 4)) (then
            (i32.store (i32.const 1024) (i32.const 99))
            (return (i32.const 0))))
        (if (call $mode (i32.const 5)) (then
            (i32.store (i32.const 1072) (i32.const 99))
            (return (i32.const 0))))
        (if (call $mode (i32.const 6)) (then (return (i32.const 47))))
        (if (call $mode (i32.const 7)) (then (return (i32.const 49))))
        (i32.store (i32.const 1056) (i32.load (i32.const 2048)))
        (i32.const 48)))"#;

pub(crate) const DIRECT_FUNCTIONS: &str = r#"
    (func (export "wreck_buffer") (result i32) i32.const 1024)
    (func (export "wreck_exchange") (param i32) (result i32) i32.const 0)"#;

pub(crate) const PAGE_MEMORY: &str = r#"(memory (export "memory") 1 1)"#;

pub(crate) fn direct(imports: &str, memory: &str, functions: &str) -> String {
    format!("(module {imports} {memory} {functions})")
}

pub(crate) fn compile(runtime: &Runtime, wat: &str) -> Module {
    Module::new(runtime.engine(), wat).unwrap()
}

pub(crate) fn open(runtime: &Runtime, module: &Module) -> Guest {
    runtime.open(module, Profile::Direct, &[]).unwrap()
}

/// Request words: bytes, version, owner, generation, sequence, caps, x, dx,
/// contact, steps, hits, mode.
pub(crate) fn request(generation: u32, mode: u32) -> Record {
    [48, 2, 7, generation, 1, 7, 0, 0, 0, 0, 0, mode]
}

/// The guest does new work and still holds its own count.
pub(crate) fn accept(guest: Guest, generation: u32, count: u32) -> Guest {
    let (guest, outcome) = guest.exchange(&request(generation, 0), 48).unwrap();
    assert_eq!(
        outcome,
        Outcome::Reply([48, 2, 7, generation, 1, 7, 0, 0, count, 0, 0, 0])
    );
    guest
}

/// Runs a mode that must end the guest.
pub(crate) fn fault(guest: Guest, mode: u32) -> Fault {
    match guest.exchange(&request(3, mode), 48) {
        Ok(_) => panic!("mode {mode} kept the guest"),
        Err(fault) => fault,
    }
}

fn refusal(runtime: &Runtime, wat: &str) -> Option<OpenError> {
    runtime
        .open(&compile(runtime, wat), Profile::Direct, &[])
        .err()
}

fn admission(runtime: &Runtime, wat: &str) -> AdmissionError {
    match refusal(runtime, wat) {
        Some(OpenError::Admission(error)) => error,
        other => panic!("expected an admission refusal, got {other:?}"),
    }
}

fn limit(fuel: u64, epochs: u64) -> Budget {
    Budget { fuel, epochs }
}

/// Thirty seconds, far past what any fuel budget here lasts, so only fuel ends
/// these calls. Broken fuel metering then fails a case instead of hanging it.
const FAR_DEADLINE: u64 = 3_000;

/// Opens a guest whose warm exchanges run under `warm`, after one good call.
fn warm(runtime: &mut Runtime, module: &Module, warm: Budget) -> Guest {
    runtime.budgets.warm_exchange = warm;
    accept(open(runtime, module), 3, 1)
}

// C. Deadlines and fuel.

#[test]
fn c1_an_epoch_deadline_stops_a_looping_guest() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let guest = warm(&mut runtime, &module, limit(1 << 32, 2));
    assert_eq!(fault(guest, 2), Fault::Trap(Trap::Interrupt));
}

/// Control: with the deadline far away the same loop ends on fuel instead.
#[test]
fn c1_control_without_a_deadline_the_loop_ends_on_fuel() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let guest = warm(&mut runtime, &module, limit(100_000, FAR_DEADLINE));
    assert_eq!(fault(guest, 2), Fault::Trap(Trap::OutOfFuel));
}

#[test]
fn c1_a_guest_keeps_its_deadline_after_its_runtime_is_dropped() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let guest = warm(&mut runtime, &module, limit(1 << 32, 2));
    drop(runtime);
    assert_eq!(fault(guest, 2), Fault::Trap(Trap::Interrupt));
}

#[test]
fn c2_zero_fuel_stops_a_warm_call() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let fed = warm(&mut runtime, &module, limit(100_000, 100));
    accept(fed, 3, 2);
    let starved = warm(&mut runtime, &module, limit(0, 100));
    assert_eq!(fault(starved, 0), Fault::Trap(Trap::OutOfFuel));
}

#[test]
fn c3_an_expired_deadline_stops_a_call() {
    let mut runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let fresh = warm(&mut runtime, &module, limit(100_000, 100));
    accept(fresh, 3, 2);
    let expired = warm(&mut runtime, &module, limit(100_000, 0));
    assert_eq!(fault(expired, 0), Fault::Trap(Trap::Interrupt));
}

#[test]
fn c4_looping_setup_code_is_bounded() {
    let mut runtime = Runtime::new().unwrap();
    runtime.budgets.setup.epochs = FAR_DEADLINE;
    let with = |start: &str, buffer: &str| {
        let functions = format!(
            r#"(func $start {start})
            (start $start)
            (func (export "wreck_buffer") (result i32) {buffer} i32.const 1024)
            (func (export "wreck_exchange") (param i32) (result i32) i32.const 0)"#
        );
        direct("", PAGE_MEMORY, &functions)
    };
    let spin = "(loop $again (br $again))";
    let ran_out = |name| {
        Some(OpenError::Call {
            name,
            fault: Fault::Trap(Trap::OutOfFuel),
        })
    };
    assert_eq!(refusal(&runtime, &with("", "")), None);
    assert_eq!(refusal(&runtime, &with(spin, "")), ran_out("instantiate"));
    assert_eq!(refusal(&runtime, &with("", spin)), ran_out("wreck_buffer"));
}

/// Each loop costs about 1.5 million fuel, so two of them fit separate budgets
/// of 2 million and not one shared budget.
const BUSY: &str = r#"
    (func $work (param $n i32)
        (loop $again
            (local.set $n (i32.sub (local.get $n) (i32.const 1)))
            (br_if $again (local.get $n))))"#;

#[test]
fn c5_every_setup_call_has_its_own_fuel() {
    let functions = format!(
        r#"{BUSY}
        (func $start (call $work (i32.const 250000)))
        (start $start)
        (func (export "wreck_buffer") (result i32)
            (call $work (i32.const 250000))
            (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32) (i32.const 0))"#
    );
    let wat = direct("", PAGE_MEMORY, &functions);
    let mut runtime = Runtime::new().unwrap();
    runtime.budgets.setup = limit(2_000_000, FAR_DEADLINE);
    assert_eq!(refusal(&runtime, &wat), None);
    // Control: a budget below one loop fails, so the loops do cost fuel.
    runtime.budgets.setup = limit(1_000_000, FAR_DEADLINE);
    assert_eq!(
        refusal(&runtime, &wat),
        Some(OpenError::Call {
            name: "instantiate",
            fault: Fault::Trap(Trap::OutOfFuel),
        })
    );
}

#[test]
fn c5_a_warm_call_gets_the_gameplay_fuel_only() {
    let functions = format!(
        r#"{BUSY}
        (func (export "wreck_buffer") (result i32) (i32.const 1024))
        (func (export "wreck_exchange") (param i32) (result i32)
            (call $work (i32.const 100000))
            (i32.const 0))"#
    );
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, &direct("", PAGE_MEMORY, &functions));
    // The first exchange may use the startup allowance. The second may not.
    let (guest, outcome) = open(&runtime, &module)
        .exchange(&request(3, 0), 48)
        .unwrap();
    assert_eq!(outcome, Outcome::Declined);
    assert_eq!(fault(guest, 0), Fault::Trap(Trap::OutOfFuel));
}

/// A guest of the Luau profile with a chosen load function.
fn script(imports: &str, load: &str) -> String {
    format!(
        r#"(module {imports}
        (memory (export "memory") 1)
        (func (export "_initialize"))
        (func (export "wreck_buffer") (result i32) i32.const 1024)
        (func (export "wreck_load") (param i32) (result i32) {load})
        (func (export "wreck_exchange") (param i32) (result i32) i32.const 0))"#
    )
}

fn script_refusal(runtime: &Runtime, wat: &str) -> Option<OpenError> {
    runtime
        .open(&compile(runtime, wat), Profile::Luau, b"x")
        .err()
}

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

// D. Exact memory limits and admission.

#[test]
fn d1_a_direct_guest_declares_exactly_one_page() {
    let runtime = Runtime::new().unwrap();
    let with = |memory: &str| direct("", memory, DIRECT_FUNCTIONS);
    assert_eq!(refusal(&runtime, &with(PAGE_MEMORY)), None);
    for (memory, minimum, maximum) in [
        (r#"(memory (export "memory") 1)"#, 1, None),
        (r#"(memory (export "memory") 1 2)"#, 1, Some(2)),
        (r#"(memory (export "memory") 2 2)"#, 2, Some(2)),
    ] {
        assert_eq!(
            admission(&runtime, &with(memory)),
            AdmissionError::Memory { minimum, maximum }
        );
    }
    for memory in ["", "(memory 1 1)"] {
        assert_eq!(
            admission(&runtime, &with(memory)),
            AdmissionError::Exports {
                missing: vec!["memory".to_owned()],
                unexpected: Vec::new(),
            }
        );
    }
}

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

/// The interpreters declare no maximum here, so only the store limit stops
/// their growth. Luau has 4 MiB, which is 64 pages.
#[test]
fn d2_luau_memory_grows_to_its_limit_and_no_further() {
    let runtime = Runtime::new().unwrap();
    // The load succeeds only if growing from one page gives the expected answer.
    let grows = |pages: u32, answer: i32| {
        let load = format!("(i32.eq (memory.grow (i32.const {pages})) (i32.const {answer}))");
        script_refusal(&runtime, &script("", &load))
    };
    assert_eq!(grows(63, 1), None);
    assert_eq!(grows(64, -1), None);
}

/// The same pair for C#, whose 64 MiB is 1,024 pages. A small module stands in
/// for the managed guest.
#[test]
fn d2_csharp_memory_grows_to_its_limit_and_no_further() {
    let runtime = Runtime::new().unwrap();
    let grows = |pages: u32, answer: i32| {
        let wat = format!(
            r#"(module
            (memory (export "memory") 1)
            (func (export "_initialize"))
            (func (export "wreck_managed_alloc") (param i32) (result i32) i32.const 1024)
            (func (export "wreck_managed_load") (param i32) (result i32)
                (i32.eq (memory.grow (i32.const {pages})) (i32.const {answer})))
            (func (export "wreck_buffer") (result i32) i32.const 1024)
            (func (export "wreck_exchange") (param i32) (result i32) i32.const 0)
            (func (export "wreck_managed_proof") (result i32) i32.const 0)
            (func (export "wreck_managed_features") (result i32) i32.const 0)
            (func (export "wreck_managed_ticks") (result i32) i32.const 0))"#
        );
        runtime
            .open(&compile(&runtime, &wat), Profile::Dotnet, b"x")
            .err()
    };
    assert_eq!(grows(1023, 1), None);
    assert_eq!(grows(1024, -1), None);
}

#[test]
fn d3_a_direct_guest_imports_nothing() {
    let runtime = Runtime::new().unwrap();
    assert_eq!(
        refusal(&runtime, &direct("", PAGE_MEMORY, DIRECT_FUNCTIONS)),
        None
    );
    for (import, memory) in [
        (r#"(import "env" "x" (func))"#, PAGE_MEMORY),
        (
            r#"(import "env" "x" (memory 1 1))"#,
            r#"(export "memory" (memory 0))"#,
        ),
        (r#"(import "env" "x" (table 1 funcref))"#, PAGE_MEMORY),
        (r#"(import "env" "x" (global i32))"#, PAGE_MEMORY),
    ] {
        assert_eq!(
            admission(&runtime, &direct(import, memory, DIRECT_FUNCTIONS)),
            AdmissionError::Import("env.x".to_owned())
        );
    }
}

#[test]
fn d4_exports_and_signatures_must_match_exactly() {
    let runtime = Runtime::new().unwrap();
    let buffer = r#"(func (export "wreck_buffer") (result i32) i32.const 1024)"#;
    let exchange = r#"(func (export "wreck_exchange") (param i32) (result i32) i32.const 0)"#;
    let with = |functions: String| direct("", PAGE_MEMORY, &functions);
    let exports = |missing: &[&str], unexpected: &[&str]| AdmissionError::Exports {
        missing: missing.iter().map(|name| (*name).to_owned()).collect(),
        unexpected: unexpected.iter().map(|name| (*name).to_owned()).collect(),
    };
    assert_eq!(
        refusal(&runtime, &with(format!("{buffer} {exchange}"))),
        None
    );
    assert_eq!(
        admission(&runtime, &with(exchange.to_owned())),
        exports(&["wreck_buffer"], &[])
    );
    assert_eq!(
        admission(&runtime, &with(buffer.to_owned())),
        exports(&["wreck_exchange"], &[])
    );
    let renamed = buffer.replace("wreck_buffer", "old_buffer");
    assert_eq!(
        admission(&runtime, &with(format!("{renamed} {exchange}"))),
        exports(&["wreck_buffer"], &["old_buffer"])
    );
    let wide = buffer.replace("(result i32) i32.const", "(result i64) i64.const");
    assert_eq!(
        admission(&runtime, &with(format!("{wide} {exchange}"))),
        AdmissionError::ExportType("wreck_buffer".to_owned())
    );
    let bare = exchange.replace("(param i32) ", "");
    assert_eq!(
        admission(&runtime, &with(format!("{buffer} {bare}"))),
        AdmissionError::ExportType("wreck_exchange".to_owned())
    );
}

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

#[test]
fn d6_tables_are_limited_in_number_and_size() {
    let runtime = Runtime::new().unwrap();
    let with = |tables: &str| direct("", PAGE_MEMORY, &format!("{tables} {DIRECT_FUNCTIONS}"));
    let refused_for = |tables: &str, reason: &str| {
        matches!(
            refusal(&runtime, &with(tables)),
            Some(OpenError::Call { name: "instantiate", fault: Fault::Host(message) })
                if message.contains(reason)
        )
    };
    let largest = "(table 65536 funcref) (table 65536 funcref)";
    assert_eq!(refusal(&runtime, &with(largest)), None);
    assert!(refused_for(
        "(table 1 funcref) (table 1 funcref) (table 1 funcref)",
        "table count too high"
    ));
    assert!(refused_for("(table 65537 funcref)", "exceeds table limits"));
}

#[test]
fn d7_interpreter_imports_match_the_profile_and_signature() {
    let runtime = Runtime::new().unwrap();
    let import = |name: &str, signature: &str| {
        let import = format!(r#"(import "wasi_snapshot_preview1" "{name}" (func {signature}))"#);
        script(&import, "i32.const 1")
    };
    let listed = import("fd_close", "(param i32) (result i32)");
    assert_eq!(script_refusal(&runtime, &listed), None);
    for (name, signature) in [
        ("fd_close", "(param i64) (result i32)"),
        ("environ_get", "(param i32 i32) (result i32)"),
    ] {
        assert!(matches!(
            script_refusal(&runtime, &import(name, signature)),
            Some(OpenError::Admission(AdmissionError::Imports(message)))
                if message.contains(name)
        ));
    }
}

// E. Recovery with healthy peers.

/// Two peers and the guest that will fail, each with one accepted call.
fn three(runtime: &Runtime, module: &Module) -> [Guest; 3] {
    [(); 3].map(|()| accept(open(runtime, module), 3, 1))
}

#[test]
fn e1_a_trap_drops_only_the_faulted_store() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let [a, b, faulted] = three(&runtime, &module);
    assert_eq!(runtime.live_guests(), 3);
    assert_eq!(fault(faulted, 1), Fault::Trap(Trap::UnreachableCodeReached));
    assert_eq!(runtime.live_guests(), 2);
    let a = accept(a, 3, 2);
    let b = accept(b, 3, 2);
    drop((a, b));
    assert_eq!(runtime.live_guests(), 0);
}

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

#[test]
fn e2_fuel_and_deadline_faults_drop_only_their_store() {
    for (budget, trap) in [
        (limit(0, 100), Trap::OutOfFuel),
        (limit(100_000, 0), Trap::Interrupt),
    ] {
        let mut runtime = Runtime::new().unwrap();
        let module = compile(&runtime, GUEST);
        let a = accept(open(&runtime, &module), 3, 1);
        let b = accept(open(&runtime, &module), 3, 1);
        let faulted = warm(&mut runtime, &module, budget);
        assert_eq!(fault(faulted, 0), Fault::Trap(trap));
        assert_eq!(runtime.live_guests(), 2);
        accept(a, 3, 2);
        accept(b, 3, 2);
    }
}

#[test]
fn e3_altered_requests_and_bad_lengths_drop_only_their_store() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    for (mode, expected) in [
        (4, Fault::AlteredRequest),
        (5, Fault::AlteredRequest),
        (6, Fault::BadLength(47)),
        (7, Fault::BadLength(49)),
    ] {
        let [a, b, faulted] = three(&runtime, &module);
        assert_eq!(fault(faulted, mode), expected);
        assert_eq!(runtime.live_guests(), 2);
        accept(a, 3, 2);
        accept(b, 3, 2);
    }
}

/// Control: a clean refusal keeps the guest and its state.
#[test]
fn e3_control_a_clean_refusal_keeps_the_guest() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let guest = accept(open(&runtime, &module), 3, 1);
    let (guest, outcome) = guest.exchange(&request(3, 3), 48).unwrap();
    assert_eq!(outcome, Outcome::Declined);
    assert_eq!(runtime.live_guests(), 1);
    accept(guest, 3, 3);
}

#[test]
fn e4_a_rebuilt_guest_starts_fresh() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    let [a, b, faulted] = three(&runtime, &module);
    assert_eq!(fault(faulted, 1), Fault::Trap(Trap::UnreachableCodeReached));
    // Same compiled module, new generation and new memory.
    accept(open(&runtime, &module), 4, 1);
    accept(a, 3, 2);
    accept(b, 3, 2);
}
