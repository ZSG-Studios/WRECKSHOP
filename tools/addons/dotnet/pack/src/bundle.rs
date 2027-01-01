//! Writes the C# payload that `reactor.c` loads. All numbers are little-endian
//! `u32`: `WRKD`, version 1, image count, total size, then per image its name
//! length, its size, the name and the image, each padded with zeros to 4 bytes.

use std::path::Path;

use crate::{Result, files, output, shown};

/// The same bounds as `MaxImages`, `MaxBytes` and the name lengths in `reactor.c`.
/// The loader also refuses framework names and names that differ only by case.
const IMAGE_COUNT: usize = 32;
const BYTE_LIMIT: usize = 4 * 1024 * 1024;
const NAME_BYTES: std::ops::RangeInclusive<usize> = 5..=127;

/// `bundle` command. The entry assembly comes first, the rest in ordinal order,
/// and the folder must hold exactly the `expected` assemblies in that order.
pub fn write(bundle: &Path, folder: &Path, entry: &str, expected: &[&str]) -> Result<String> {
    let mut names = files::assemblies(folder, IMAGE_COUNT)?;
    let at = names
        .iter()
        .position(|name| name == entry)
        .ok_or_else(|| format!("no entry assembly {}", shown(entry)))?;
    let entry = names.remove(at);
    names.insert(0, entry);
    if names != expected {
        let found = shown(&names.join(", "));
        return Err(format!("unexpected C# assemblies: {found}"));
    }

    let mut images = Vec::with_capacity(names.len());
    for name in names {
        let image = files::read(&folder.join(&name), BYTE_LIMIT)?;
        images.push((name, image));
    }
    let bytes = encode(&images)?;
    output::create(bundle, &bytes)?;
    Ok(format!(
        "bundled {} assemblies, {} bytes",
        images.len(),
        bytes.len()
    ))
}

fn encode(images: &[(String, Vec<u8>)]) -> Result<Vec<u8>> {
    if images.is_empty() || images.len() > IMAGE_COUNT {
        return Err(format!(
            "a bundle holds 1 to {IMAGE_COUNT} images, not {}",
            images.len()
        ));
    }
    let mut out = b"WRKD".to_vec();
    out.extend(1u32.to_le_bytes());
    out.extend((images.len() as u32).to_le_bytes());
    out.extend([0; 4]); // total size, known at the end
    for (name, image) in images {
        let plain = name
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || b"._-".contains(&byte));
        if !NAME_BYTES.contains(&name.len())
            || !plain
            || !name.ends_with(".dll")
            || name.starts_with('.')
            || name.contains("..")
        {
            return Err(format!("bad assembly name {name:?}"));
        }
        if !image.starts_with(b"MZ") {
            return Err(format!("{name} is not an assembly"));
        }
        // Checked before growing, so the output stays bounded.
        if image.len() > BYTE_LIMIT - out.len().min(BYTE_LIMIT) {
            return Err(format!(
                "the C# payload exceeds the {BYTE_LIMIT} byte guest limit"
            ));
        }
        out.extend((name.len() as u32).to_le_bytes());
        out.extend((image.len() as u32).to_le_bytes());
        for part in [name.as_bytes(), image] {
            out.extend_from_slice(part);
            out.resize(out.len().next_multiple_of(4), 0);
        }
    }
    if out.len() > BYTE_LIMIT {
        return Err(format!(
            "the C# payload exceeds the {BYTE_LIMIT} byte guest limit"
        ));
    }
    let total = out.len() as u32;
    out[12..16].copy_from_slice(&total.to_le_bytes());
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn image(name: &str, bytes: &[u8]) -> (String, Vec<u8>) {
        (name.to_owned(), bytes.to_vec())
    }

    include!("tests/bundle/encodes_the_envelope_byte_for_byte.rs");
    include!("tests/bundle/refuses_what_the_loader_would_refuse.rs");
    include!("tests/bundle/refuses_an_oversized_bundle.rs");
}
