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

    #[test]
    fn the_command_runs_the_cases_for_a_direct_guest() {
        let test = "direct";
        assert_eq!(command(test, "direct", CORRECT), None);
        assert_eq!(
            command(test, "direct", &declining(CORRECT)).as_deref(),
            Some(DECLINED)
        );
    }

    #[test]
    fn the_command_runs_the_cases_for_a_script_guest() {
        let test = "script";
        let guest = with_exports(SCRIPT);
        assert_eq!(command(test, "luau", &guest), None);
        assert_eq!(
            command(test, "luau", &declining(&guest)).as_deref(),
            Some(DECLINED)
        );
    }

    #[test]
    fn the_command_checks_the_managed_counters() {
        let test = "managed";
        // 51 ticks are the 16 accepted requests and the 35 recoveries.
        let correct = managed(51, 1, 0xffff);
        assert_eq!(command(test, "dotnet", &correct), None);
        assert_eq!(
            command(test, "dotnet", &declining(&correct)).as_deref(),
            Some(DECLINED)
        );
        for (wat, reason) in [
            (
                managed(50, 1, 0xffff),
                "wreck_managed_ticks: expected 0x33, got 0x32",
            ),
            (
                managed(51, 0, 0xffff),
                "wreck_managed_proof: expected 0x1, got 0x0",
            ),
            (
                managed(51, 1, 0x7fff),
                "wreck_managed_features: expected 0xffff, got 0x7fff",
            ),
        ] {
            assert_eq!(command(test, "dotnet", &wat).as_deref(), Some(reason));
        }
    }

    /// Every required export is present, so only the extra one can refuse it.
    #[test]
    fn refuses_an_extra_export() {
        let runtime = Runtime::new().unwrap();
        let extra = with_exports(r#"(func (export "other_buffer"))"#);
        match refusal(&runtime, &extra, Profile::Direct) {
            Some(OpenError::Admission(AdmissionError::Exports {
                missing,
                unexpected,
            })) => {
                assert!(missing.is_empty());
                assert_eq!(unexpected, ["other_buffer"]);
            }
            other => panic!("expected the extra export to be refused, got {other:?}"),
        }
    }

    #[test]
    fn direct_guests_cannot_import_host_functions() {
        let runtime = Runtime::new().unwrap();
        let wat = r#"(module
            (import "wasi_snapshot_preview1" "fd_close" (func (param i32) (result i32))))"#;
        assert_eq!(
            refusal(&runtime, wat, Profile::Direct),
            Some(OpenError::Admission(AdmissionError::Import(
                "wasi_snapshot_preview1.fd_close".to_owned()
            )))
        );
        assert!(imports_admitted(refusal(&runtime, wat, Profile::Luau)));
    }

    #[test]
    fn runtime_imports_are_limited_to_the_selected_profile() {
        let runtime = Runtime::new().unwrap();
        let wat = r#"(module
            (import "wasi_snapshot_preview1" "environ_get" (func (param i32 i32) (result i32))))"#;
        assert!(imports_refused(
            refusal(&runtime, wat, Profile::Luau),
            "environ_get"
        ));
        assert!(imports_admitted(refusal(&runtime, wat, Profile::Dotnet)));
        let other = r#"(module (import "env" "other" (func)))"#;
        assert!(imports_refused(
            refusal(&runtime, other, Profile::Dotnet),
            "other"
        ));
    }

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

    #[test]
    fn refuses_a_guest_with_other_export_names() {
        let runtime = Runtime::new().unwrap();
        let refused = |memory, names| refusal(&runtime, &named(memory, names), Profile::Direct);
        assert_eq!(refused("1 1", NAMES), None);
        // The name comes first, so an old guest with more memory reports it too.
        for (memory, names, absent) in [
            ("1 1", ["old_buffer", "old_exchange"], "wreck_buffer"),
            ("1 1", ["wreck_buffer", "old_exchange"], "wreck_exchange"),
            ("17", ["old_buffer", "old_exchange"], "wreck_buffer"),
        ] {
            let refusal = refused(memory, names);
            assert!(
                matches!(
                    &refusal,
                    Some(OpenError::Admission(AdmissionError::Exports { missing, .. }))
                        if missing.iter().any(|name| name == absent)
                ),
                "expected {absent} to be missing, got {refusal:?}"
            );
        }
    }

    #[test]
    fn direct_guests_declare_exactly_one_page() {
        let runtime = Runtime::new().unwrap();
        for memory in ["0 1", "1", "1 2", "2 2", "17"] {
            let refusal = refusal(&runtime, &named(memory, NAMES), Profile::Direct);
            assert!(
                matches!(
                    refusal,
                    Some(OpenError::Admission(AdmissionError::Memory { .. }))
                ),
                "{memory}: {refusal:?}"
            );
        }
    }

    #[test]
    fn rejects_excess_memory_and_incomplete_exchange_buffers() {
        let runtime = Runtime::new().unwrap();
        let large = direct("", r#"(memory (export "memory") 65 65)"#, DIRECT_FUNCTIONS);
        assert_eq!(
            refusal(&runtime, &large, Profile::Direct),
            Some(OpenError::Admission(AdmissionError::Memory {
                minimum: 65,
                maximum: Some(65)
            }))
        );
        let buffer_at = |offset: u32| {
            let functions = format!(
                r#"(func (export "wreck_buffer") (result i32) i32.const {offset})
                (func (export "wreck_exchange") (param i32) (result i32) i32.const 0)"#
            );
            direct("", r#"(memory (export "memory") 1 1)"#, &functions)
        };
        assert_eq!(
            refusal(&runtime, &buffer_at(65473), Profile::Direct),
            Some(OpenError::InvalidBuffer)
        );
        assert_eq!(refusal(&runtime, &buffer_at(65472), Profile::Direct), None);
    }

    #[test]
    fn separate_stores_do_not_share_memory_or_fuel() {
        let runtime = Runtime::new().unwrap();
        let module = compile(&runtime, GUEST);
        let a = accept(open(&runtime, &module), 3, 1);
        let a = accept(a, 3, 2);
        let b = accept(open(&runtime, &module), 3, 1);
        assert_eq!(fault(a, 2), Fault::Trap(Trap::OutOfFuel));
        accept(b, 3, 2);
    }
}
