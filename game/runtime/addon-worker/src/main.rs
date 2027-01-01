// The Windows product builder binds this crate to its reviewed source bytes.
#[cfg(all(windows, not(test)))]
const _: Option<&str> = option_env!("WRECKSHOP_PRODUCT_WORKER_INPUT_SHA256");

#[path = "../../bindings/mod.rs"]
mod bindings;
mod check;
mod guest;
#[cfg(windows)]
mod job;
mod live;
#[cfg(test)]
mod unwind;

use std::io::{self, Read};
use wasmtime::{Engine, Module};

// Limit the standalone validator's input before allocating more guest bytes.
const MAX_INPUT_BYTES: u64 = 64 * 1024 * 1024;

fn read_limited(input: impl Read, limit: u64) -> io::Result<Vec<u8>> {
    let mut module = Vec::new();
    input.take(limit + 1).read_to_end(&mut module)?;
    if module.len() as u64 > limit {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "input exceeds size limit",
        ));
    }
    Ok(module)
}

fn validate(input: impl Read, limit: u64) -> Result<(), Box<dyn std::error::Error>> {
    let module = read_limited(input, limit)?;
    // Validate the binary format only. No guest code runs and no host imports are exposed.
    Module::validate(&Engine::default(), &module)?;
    Ok(())
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<_> = std::env::args_os().skip(1).collect();
    match args.split_first() {
        None => validate(io::stdin().lock(), MAX_INPUT_BYTES),
        Some((flag, rest)) if flag == "--check-addon" => {
            check::run(rest).map_err(|e| format!("{e:#}").into())
        }
        Some((flag, rest)) if flag == "--measure-addon" => {
            check::measure::parent(rest).map_err(|e| format!("{e:#}").into())
        }
        Some((flag, rest)) if flag == check::measure::CHILD => {
            check::measure::child(rest).map_err(|e| format!("{e:#}").into())
        }
        Some((flag, [])) if flag == "--live" => live::run().map_err(Into::into),
        _ => Err(
            "usage: wreckshop-worker [--live | --check-addon | --measure-addon <profile> <module.wasm> [payload]]"
                .into(),
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    include!("cases/main/accepts_an_empty_wasm_module.rs");

    include!("cases/main/rejects_invalid_or_oversized_input.rs");
}
