//! Measures one guest's fuel and its worker's committed memory. It is for
//! diagnosis only, and live play never runs it.
//!
//! The parent starts this same program as the Host starts a live worker, and
//! holds it in the same job. The job then reports the child's peak memory.

use super::{cases, read};
use crate::guest::{LoadFuel, Profile, Runtime};
use std::{
    ffi::OsString,
    io::{self, Read},
    time::Instant,
};
use wasmtime::{Module, Result, format_err};

pub(crate) const CHILD: &str = "--measure-child";
/// Stands in for the profile. The child then only compiles a generated module
/// that is as large as a module may be.
const LARGEST: &str = "largest";

#[derive(Debug, PartialEq, Eq)]
struct Fuel {
    load: LoadFuel,
    first: u64,
    later: u64,
    later_case: &'static str,
}

/// Runs the same exchanges as the check. A guest that fails has no reading.
fn fuel(
    runtime: &Runtime,
    module: &Module,
    profile: Profile,
    payload: &[u8],
) -> Result<Fuel> {
    let guest = runtime.open(module, profile, payload)?;
    let load = guest.load_fuel();
    let mut first = None;
    let (mut later, mut later_case) = (0, "none");
    cases::run_observed(guest, |case, guest| {
        if first.is_none() {
            first = Some(guest.exchange_fuel(true));
            return;
        }
        let used = guest.exchange_fuel(false);
        if used > later {
            (later, later_case) = (used, case);
        }
    })?;
    Ok(Fuel {
        load,
        first: first.ok_or_else(|| format_err!("no exchange ran"))?,
        later,
        later_case,
    })
}

pub(crate) fn child(args: &[OsString]) -> Result<()> {
    // The byte arrives once the job holds this process.
    io::stdin().read_exact(&mut [0])?;
    if args.len() == 1 && args[0] == LARGEST {
        let bytes = largest_module(super::super::MAX_INPUT_BYTES as usize);
        let runtime = Runtime::new()?;
        let started = Instant::now();
        runtime.compile(&bytes)?;
        println!(
            "MEASURE profile={LARGEST} module_bytes={} compile_ns={}",
            bytes.len(),
            started.elapsed().as_nanos()
        );
        return Ok(());
    }
    let (profile, bytes, payload) = read(args)?;
    let runtime = Runtime::new()?;
    let started = Instant::now();
    let module = runtime.compile(&bytes)?;
    let compiled = started.elapsed();
    let Fuel {
        load,
        first,
        later,
        later_case,
    } = fuel(&runtime, &module, profile, &payload)?;
    println!(
        "MEASURE profile={profile:?} module_bytes={} compile_ns={} load_fuel={} load_call={:?} \
         first_fuel={first} later_fuel={later} later_case={later_case}",
        bytes.len(),
        compiled.as_nanos(),
        load.fuel,
        load.name,
    );
    Ok(())
}

#[cfg(not(windows))]
pub(crate) fn parent(_: &[OsString]) -> Result<()> {
    wasmtime::bail!("--measure-addon needs a Windows job")
}

#[cfg(windows)]
pub(crate) fn parent(args: &[OsString]) -> Result<()> {
    use crate::job::{DETACHED_PROCESS, Job, WORKER_MEMORY};
    use std::{
        io::Write,
        os::windows::process::CommandExt,
        process::{Command, Stdio},
    };

    let mut child = Command::new(std::env::current_exe()?)
        .arg(CHILD)
        .args(args)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .creation_flags(DETACHED_PROCESS)
        .spawn()?;
    let job = match Job::confine(&child, WORKER_MEMORY) {
        Ok(job) => job,
        Err(error) => {
            let _ = child.kill();
            let _ = child.wait();
            return Err(error.into());
        }
    };
    // If the child is already gone, its exit status says more than this error.
    let _ = child.stdin.take().expect("piped stdin").write_all(&[1]);
    let output = child.wait_with_output()?;
    print!("{}", String::from_utf8_lossy(&output.stdout));
    // Printed for a failed guest too. Reaching the cap is a finding.
    println!(
        "MEMORY peak_commit_bytes={} cap_bytes={WORKER_MEMORY} job_processes={}",
        job.peak_memory()?,
        job.processes()?
    );
    wasmtime::ensure!(
        output.status.success(),
        "the measured worker failed: {}",
        output.status
    );
    Ok(())
}

fn leb128(mut value: usize) -> Vec<u8> {
    let mut bytes = Vec::new();
    while value > 0x7F {
        bytes.push((value & 0x7F) as u8 | 0x80);
        value >>= 7;
    }
    bytes.push(value as u8);
    bytes
}

/// A valid module of at most `limit` bytes. Almost all of it is code, in many
/// functions of plain arithmetic. Other code may cost more to compile.
fn largest_module(limit: usize) -> Vec<u8> {
    // local.get 0, local.get 0, i32.add, local.set 0
    const STEP: [u8; 7] = [0x20, 0, 0x20, 0, 0x6A, 0x21, 0];
    const STEPS: usize = 9_000;

    // One i32 local, then the steps and the end.
    let mut body = vec![1, 1, 0x7F];
    body.extend(STEP.repeat(STEPS));
    body.push(0x0B);
    let mut function = leb128(body.len());
    function.append(&mut body);

    // Each function also takes one byte in the function section. The rest is
    // room for the header and the section lengths.
    let functions = (limit - 64) / (function.len() + 1);
    let count = leb128(functions);
    let mut module = b"\0asm\x01\0\0\0".to_vec();
    // One type without parameters or results.
    module.extend([1, 4, 1, 0x60, 0, 0]);
    module.push(3);
    module.extend(leb128(count.len() + functions));
    module.extend(&count);
    module.resize(module.len() + functions, 0);
    module.push(10);
    module.extend(leb128(count.len() + functions * function.len()));
    module.extend(&count);
    for _ in 0..functions {
        module.extend(&function);
    }
    module
}

#[cfg(test)]
mod tests {
    use super::super::{cases::tests::CORRECT, faults::compile};
    use super::*;

    include!("cases/measure/load_first_and_later_fuel_are_separate.rs");
    include!("cases/measure/the_largest_module_is_valid_and_fits_the_limit.rs");
}
