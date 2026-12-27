use std::io::{self, Read};
use wasmtime::{Engine, Module};

// Limit the standalone validator's input before allocating more guest bytes.
const MAX_INPUT_BYTES: u64 = 64 * 1024 * 1024;

fn validate(input: impl Read, limit: u64) -> Result<(), Box<dyn std::error::Error>> {
    let mut module = Vec::new();
    input.take(limit + 1).read_to_end(&mut module)?;
    if module.len() as u64 > limit {
        return Err(io::Error::new(io::ErrorKind::InvalidData, "module exceeds input limit").into());
    }
    // Validate the binary format only. No guest code runs and no host imports are exposed.
    Module::validate(&Engine::default(), &module)?;
    Ok(())
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    validate(io::stdin().lock(), MAX_INPUT_BYTES)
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
