//! Explicit development check for the WRECKSHOP movement examples.
//! Production stdin validation never instantiates a module.
#[cfg(test)]
mod cases;
#[cfg(test)]
pub(crate) mod faults;

use crate::{
    bindings::Record,
    guest::{Guest, Outcome, Profile, Query, Runtime},
};
use std::{ffi::OsString, fs::File};
use wasmtime::{Result, bail, ensure, format_err};

/// One exchange. `None` expects the guest to decline.
fn expect(
    guest: Guest,
    name: &str,
    request: Record,
    length: u32,
    expected: Option<Record>,
) -> Result<Guest> {
    let (guest, outcome) = guest
        .exchange(&request, length)
        .map_err(|fault| format_err!("{name}: exchange failed: {fault}"))?;
    match (outcome, expected) {
        (Outcome::Reply(actual), Some(reply)) => {
            ensure!(actual == reply, "{name}: unexpected reply {actual:?}");
        }
        (Outcome::Declined, None) => {}
        (Outcome::Declined, Some(_)) => bail!("{name}: expected 48 bytes, got 0"),
        (Outcome::Reply(_), None) => bail!("{name}: invalid request accepted"),
    }
    Ok(guest)
}

fn exchanges(mut guest: Guest, profile: Profile) -> Result<()> {
    // ABI v2. The signed coordinates are encoded as little-endian two's-complement words.
    let x = (-320i32) as u32;
    let neg = (-1i32) as u32;
    let request = [48, 2, 17, 3, 41, 7, x, neg, 1, 15, 2, 0];
    let reply = [48, 2, 17, 3, 41, 7, neg, x, 16, 3, 1, 0];
    guest = expect(guest, "move and contact", request, 48, Some(reply))?;
    guest = expect(guest, "short exchange", request, 47, None)?;
    for (name, word, invalid) in [
        ("length", 0, 47),
        ("version", 1, 3),
        ("owner", 2, 0),
        ("generation", 3, 0),
        ("sequence", 4, 0),
        ("unknown grant", 5, 8),
        ("no move grant", 5, 6),
        ("no read grant", 5, 5),
        ("no contact grant", 5, 3),
        ("position", 6, 9001),
        ("movement", 7, 2),
        ("contact", 8, 2),
        ("overflow", 9, u32::MAX),
        ("hits", 10, 16),
        ("reserved", 11, 1),
    ] {
        let mut bad = request;
        bad[word] = invalid;
        guest = expect(guest, name, bad, 48, None)?;
    }
    guest = expect(
        guest,
        "no grants",
        [48, 2, 17, 3, 42, 0, 0, 0, 0, 16, 3, 0],
        48,
        Some([48, 2, 17, 3, 42, 0, 0, 0, 17, 3, 0, 0]),
    )?;
    guest = expect(
        guest,
        "resume",
        [48, 2, 17, 3, 43, 3, 9000, 1, 0, 17, 3, 0],
        48,
        Some([48, 2, 17, 3, 43, 3, 1, 9000, 18, 3, 0, 0]),
    )?;
    if profile == Profile::Dotnet {
        // Check that rejected requests did not advance the managed counter.
        for (query, name, expected) in [
            (Query::Ticks, "wreck_managed_ticks", 3),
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
