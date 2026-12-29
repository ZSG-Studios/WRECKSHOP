//! Explicit development check for the WRECKSHOP movement examples.
//! Production stdin validation never instantiates a module.
mod cases;
#[cfg(test)]
mod checkpoint;
#[cfg(test)]
pub(crate) mod faults;

use crate::guest::{Guest, Profile, Query, Runtime};
use std::{ffi::OsString, fs::File};
use wasmtime::{Result, bail, ensure, format_err};

fn exchanges(guest: Guest, profile: Profile) -> Result<()> {
    let (mut guest, passed) = cases::run(guest)?;
    let counts = passed.counts;
    println!("CASES {}", passed.ids.join(" "));
    println!(
        "{} accepted, {} refused, {} recovered",
        counts.accepted, counts.refused, counts.recovered
    );
    if profile == Profile::Dotnet {
        // Check that rejected requests did not advance the managed counter.
        for (query, name, expected) in [
            (Query::Ticks, "wreck_managed_ticks", 51),
            (Query::Proof, "wreck_managed_proof", 1),
            (Query::Features, "wreck_managed_features", 0xffff),
        ] {
            let (answered, actual) = guest
                .query(query)
                .map_err(|fault| format_err!("{name} failed: {fault}"))?;
            ensure!(
                actual == expected,
                "{name}: expected {expected:#x}, got {actual:#x}"
            );
            guest = answered;
        }
    }
    Ok(())
}

pub(crate) fn run(args: &[OsString]) -> Result<()> {
    let profile = match args.first().and_then(|s| s.to_str()) {
        Some("direct") => Profile::Direct,
        Some("luau") => Profile::Luau,
        Some("dotnet") => Profile::Dotnet,
        _ => bail!("expected direct, luau or dotnet"),
    };
    ensure!(
        args.len() == if profile == Profile::Direct { 2 } else { 3 },
        "usage: --check-addon <profile> <module.wasm> [payload]"
    );
    let bytes = super::read_limited(File::open(&args[1])?, super::MAX_INPUT_BYTES)?;
    let payload = if args.len() == 3 {
        super::read_limited(File::open(&args[2])?, profile.payload_limit())?
    } else {
        Vec::new()
    };
    let runtime = Runtime::new()?;
    let module = runtime.compile(&bytes)?;
    exchanges(runtime.open(&module, profile, &payload)?, profile)?;
    println!("PASS  ABI v2 movement, permissions, malformed inputs and recovery");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::cases::tests::CORRECT;
    use super::faults::{DIRECT_FUNCTIONS, GUEST, accept, compile, direct, fault, open};
    use super::*;
    use crate::guest::{AdmissionError, Fault, OpenError};
    use wasmtime::Trap;

    fn refusal(runtime: &Runtime, wat: &str, profile: Profile) -> Option<OpenError> {
        let payload: &[u8] = if profile == Profile::Direct {
            b""
        } else {
            b"x"
        };
        runtime.open(&compile(runtime, wat), profile, payload).err()
    }

    /// The imports passed and only the missing exports refused the module.
    fn imports_admitted(refused: Option<OpenError>) -> bool {
        matches!(
            refused,
            Some(OpenError::Admission(AdmissionError::Exports { .. }))
        )
    }

    fn imports_refused(refused: Option<OpenError>, name: &str) -> bool {
        matches!(
            refused,
            Some(OpenError::Admission(AdmissionError::Imports(message))) if message.contains(name)
        )
    }

    /// Runs the command on files, as `--check-addon` does. Script and C# guests
    /// get a payload file. Returns the reason it failed.
    fn command(test: &str, profile: &str, wat: &str) -> Option<String> {
        let folder = std::env::temp_dir().join(format!("wreck-{test}-{}", std::process::id()));
        std::fs::create_dir_all(&folder).unwrap();
        let module = folder.join("module.wasm");
        std::fs::write(&module, wat::parse_str(wat).unwrap()).unwrap();
        let mut args: Vec<OsString> = vec![profile.into(), module.into()];
        if profile != "direct" {
            let payload = folder.join("payload");
            std::fs::write(&payload, b"x").unwrap();
            args.push(payload.into());
        }
        let failure = run(&args).err().map(|error| format!("{error:#}"));
        std::fs::remove_dir_all(&folder).unwrap();
        failure
    }

    /// The correct guest with further exports.
    fn with_exports(exports: &str) -> String {
        let buffer = r#"(func (export "wreck_buffer")"#;
        assert_eq!(CORRECT.matches(buffer).count(), 1);
        CORRECT.replace(buffer, &format!("{exports}\n{buffer}"))
    }

    /// The same guest, declining every request.
    fn declining(wat: &str) -> String {
        let first = "(i32.ne (local.get $length) (i32.const 48))";
        assert_eq!(wat.matches(first).count(), 1);
        wat.replace(first, "(i32.const 1)")
    }

    const SCRIPT: &str = r#"(func (export "_initialize"))
        (func (export "wreck_load") (param i32) (result i32) (i32.const 1))"#;

    fn managed(ticks: u32, proof: u32, features: u32) -> String {
        with_exports(&format!(
            r#"(func (export "_initialize"))
            (func (export "wreck_managed_alloc") (param i32) (result i32) (i32.const 2048))
            (func (export "wreck_managed_load") (param i32) (result i32) (i32.const 1))
            (func (export "wreck_managed_ticks") (result i32) (i32.const {ticks}))
            (func (export "wreck_managed_proof") (result i32) (i32.const {proof}))
            (func (export "wreck_managed_features") (result i32) (i32.const {features}))"#
        ))
    }

    const DECLINED: &str = "V1: valid request declined";

    include!("cases/check/the_command_runs_the_cases_for_a_direct_guest.rs");

    include!("cases/check/the_command_runs_the_cases_for_a_script_guest.rs");

    include!("cases/check/the_command_checks_the_managed_counters.rs");

    include!("cases/check/refuses_an_extra_export.rs");

    include!("cases/check/direct_guests_cannot_import_host_functions.rs");

    include!("cases/check/runtime_imports_are_limited_to_the_selected_profile.rs");

    /// A direct guest with these memory limits and export names.
    fn named(memory: &str, [buffer, exchange]: [&str; 2]) -> String {
        let functions = format!(
            r#"(func (export "{buffer}") (result i32) i32.const 1024)
            (func (export "{exchange}") (param i32) (result i32) i32.const 0)"#
        );
        let memory = format!(r#"(memory (export "memory") {memory})"#);
        direct("", &memory, &functions)
    }

    const NAMES: [&str; 2] = ["wreck_buffer", "wreck_exchange"];

    include!("cases/check/refuses_a_guest_with_other_export_names.rs");

    include!("cases/check/direct_guests_declare_exactly_one_page.rs");

    include!("cases/check/rejects_excess_memory_and_incomplete_exchange_buffers.rs");

    include!("cases/check/separate_stores_do_not_share_memory_or_fuel.rs");
}
