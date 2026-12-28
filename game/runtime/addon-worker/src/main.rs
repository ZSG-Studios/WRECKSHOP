#[path = "../../bindings/mod.rs"]
mod bindings;
mod check;
mod guest;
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
        Some((flag, [])) if flag == "--live" => live::run().map_err(Into::into),
        _ => Err(
            "usage: wreckshop-worker [--live | --check-addon <profile> <module.wasm> [payload]]"
                .into(),
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_an_empty_wasm_module() {
        assert!(validate(&b"\0asm\x01\0\0\0"[..], 8).is_ok());
    }

    #[test]
    fn rejects_invalid_or_oversized_input() {
        assert!(validate(&b"bad"[..], 8).is_err());
        assert!(validate(&b"\0asm\x01\0\0\0"[..], 7).is_err());
    }
}
