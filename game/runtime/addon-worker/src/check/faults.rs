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

include!("cases/faults/c1_an_epoch_deadline_stops_a_looping_guest.rs");

include!("cases/faults/c1_control_without_a_deadline_the_loop_ends_on_fuel.rs");

include!("cases/faults/c1_a_guest_keeps_its_deadline_after_its_runtime_is_dropped.rs");

include!("cases/faults/c2_zero_fuel_stops_a_warm_call.rs");

include!("cases/faults/c3_an_expired_deadline_stops_a_call.rs");

include!("cases/faults/c4_looping_setup_code_is_bounded.rs");

/// Each loop costs about 1.5 million fuel, so two of them fit separate budgets
/// of 2 million and not one shared budget.
const BUSY: &str = r#"
    (func $work (param $n i32)
        (loop $again
            (local.set $n (i32.sub (local.get $n) (i32.const 1)))
            (br_if $again (local.get $n))))"#;

include!("cases/faults/c5_every_setup_call_has_its_own_fuel.rs");

include!("cases/faults/c5_a_warm_call_gets_the_gameplay_fuel_only.rs");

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

include!("cases/faults/c6_a_looping_load_ends_on_its_own_budget.rs");

// D. Exact memory limits and admission.

include!("cases/faults/d1_a_direct_guest_declares_exactly_one_page.rs");

include!("cases/faults/d2_memory_cannot_grow_past_one_page.rs");

include!("cases/faults/d2_control_growth_succeeds_under_a_two_page_limit.rs");

include!("cases/faults/d2_luau_memory_grows_to_its_limit_and_no_further.rs");

include!("cases/faults/d2_csharp_memory_grows_to_its_limit_and_no_further.rs");

include!("cases/faults/d3_a_direct_guest_imports_nothing.rs");

include!("cases/faults/d4_exports_and_signatures_must_match_exactly.rs");

include!("cases/faults/d5_shared_wide_and_second_memories_are_refused.rs");

include!("cases/faults/d6_tables_are_limited_in_number_and_size.rs");

include!("cases/faults/d7_interpreter_imports_match_the_profile_and_signature.rs");

// E. Recovery with healthy peers.

/// Two peers and the guest that will fail, each with one accepted call.
fn three(runtime: &Runtime, module: &Module) -> [Guest; 3] {
    [(); 3].map(|()| accept(open(runtime, module), 3, 1))
}

include!("cases/faults/e1_a_trap_drops_only_the_faulted_store.rs");

include!("cases/faults/e1_control_a_kept_store_carries_on_after_a_trap.rs");

include!("cases/faults/e2_fuel_and_deadline_faults_drop_only_their_store.rs");

include!("cases/faults/e3_altered_requests_and_bad_lengths_drop_only_their_store.rs");

include!("cases/faults/e3_control_a_clean_refusal_keeps_the_guest.rs");

include!("cases/faults/e4_a_rebuilt_guest_starts_fresh.rs");
