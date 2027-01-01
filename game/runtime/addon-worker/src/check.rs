//! Explicit development check for the WRECKSHOP movement examples.
//! Production stdin validation never instantiates a module.
mod cases;
#[cfg(test)]
mod checkpoint;
#[cfg(test)]
pub(crate) mod faults;
pub(crate) mod measure;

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

/// Reads the profile, module and payload that both commands take.
fn read(args: &[OsString]) -> Result<(Profile, Vec<u8>, Vec<u8>)> {
    let profile = match args.first().and_then(|s| s.to_str()) {
        Some("direct") => Profile::Direct,
        Some("luau") => Profile::Luau,
        Some("dotnet") => Profile::Dotnet,
        _ => bail!("expected direct, luau or dotnet"),
    };
    ensure!(
        args.len() == if profile == Profile::Direct { 2 } else { 3 },
        "usage: --check-addon | --measure-addon <profile> <module.wasm> [payload]"
    );
    let bytes = super::read_limited(File::open(&args[1])?, super::MAX_INPUT_BYTES)?;
    let payload = if args.len() == 3 {
        super::read_limited(File::open(&args[2])?, profile.payload_limit())?
    } else {
        Vec::new()
    };
    Ok((profile, bytes, payload))
}

pub(crate) fn run(args: &[OsString]) -> Result<()> {
    let (profile, bytes, payload) = read(args)?;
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
    use std::{
        fs,
        io::ErrorKind,
        path::{Component, Path, PathBuf},
        sync::atomic::{AtomicU64, Ordering},
    };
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

    fn fixture_root() -> PathBuf {
        let workspace = Path::new(env!("CARGO_MANIFEST_DIR"))
            .ancestors()
            .nth(3)
            .expect("worker crate must be under game/runtime")
            .canonicalize()
            .expect("worker checkout must be accessible");
        if let Some(root) = std::env::var_os("WRECKSHOP_WORKER_CHECK_ROOT") {
            let root = PathBuf::from(root);
            assert!(
                root.is_absolute()
                    && !root.components().any(|part| part == Component::ParentDir)
                    && fs::symlink_metadata(&root).is_ok_and(|info| info.is_dir()),
                "expected an existing absolute WRECKSHOP_WORKER_CHECK_ROOT directory"
            );
            let root = root.canonicalize().expect("worker fixture root must be accessible");
            let data = workspace.join(".data");
            let scratch = data.canonicalize().expect("worker scratch must be accessible");
            assert!(
                fs::symlink_metadata(data).is_ok_and(|info| info.is_dir())
                    && scratch.parent() == Some(workspace.as_path())
                    && root != scratch
                    && root.starts_with(&scratch),
                "worker fixture root must be inside checkout scratch"
            );
            return root;
        }

        // Direct Cargo runs also stay in this checkout's ignored scratch.
        let mut root = workspace.to_path_buf();
        for component in [".data", "testing", "worker-check-cargo"] {
            root.push(component);
            match fs::create_dir(&root) {
                Ok(()) => {}
                Err(error) if error.kind() == ErrorKind::AlreadyExists => {}
                Err(error) => panic!("cannot create worker fixture root {root:?}: {error}"),
            }
            assert!(
                fs::symlink_metadata(&root).is_ok_and(|info| info.is_dir()),
                "expected an ordinary worker fixture directory: {root:?}"
            );
        }
        root
    }

    struct FixtureDirectory(PathBuf);

    impl FixtureDirectory {
        fn create(test: &str) -> Self {
            static NEXT: AtomicU64 = AtomicU64::new(0);
            let root = fixture_root();
            loop {
                let ordinal = NEXT.fetch_add(1, Ordering::Relaxed);
                let folder = root.join(format!("case-{}-{ordinal}", std::process::id()));
                match fs::create_dir(&folder) {
                    Ok(()) => return Self(folder),
                    Err(error) if error.kind() == ErrorKind::AlreadyExists => continue,
                    Err(error) => panic!("cannot create worker fixture for {test}: {error}"),
                }
            }
        }
    }

    impl Drop for FixtureDirectory {
        fn drop(&mut self) {
            if let Err(error) = fs::remove_dir_all(&self.0)
                && !std::thread::panicking()
            {
                panic!("cannot remove worker fixture directory {:?}: {error}", self.0);
            }
        }
    }

    /// Runs the command on files, as `--check-addon` does. Script and C# guests
    /// get a payload file. Returns the reason it failed.
    fn command(test: &str, profile: &str, wat: &str) -> Option<String> {
        let folder = FixtureDirectory::create(test);
        let module = folder.0.join("module.wasm");
        fs::write(&module, wat::parse_str(wat).unwrap()).unwrap();
        let mut args: Vec<OsString> = vec![profile.into(), module.into()];
        if profile != "direct" {
            let payload = folder.0.join("payload");
            fs::write(&payload, b"x").unwrap();
            args.push(payload.into());
        }
        run(&args).err().map(|error| format!("{error:#}"))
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
