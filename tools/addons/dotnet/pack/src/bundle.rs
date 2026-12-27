//! Writes the C# payload that `reactor.c` loads. All numbers are little-endian
//! `u32`: `WRKD`, version 1, image count, total size, then per image its name
//! length, its size, the name and the image, each padded with zeros to 4 bytes.

use std::{fs, path::Path};

use crate::{Result, files};

/// The same bounds as `MaxImages`, `MaxBytes` and the name rule in `reactor.c`.
const IMAGE_COUNT: usize = 32;
const BYTE_LIMIT: usize = 4 * 1024 * 1024;
const NAME_BYTES: std::ops::RangeInclusive<usize> = 5..=127;

/// `bundle` command. The entry assembly comes first, the rest in ordinal order,
/// and the folder must hold exactly the `expected` assemblies in that order.
pub fn write(output: &Path, folder: &Path, entry: &str, expected: &[&str]) -> Result<String> {
    let mut names = files::assemblies(folder, IMAGE_COUNT)?;
    let at = names
        .iter()
        .position(|name| name == entry)
        .ok_or_else(|| format!("no entry assembly {entry}"))?;
    let entry = names.remove(at);
    names.insert(0, entry);
    if names != expected {
        return Err(format!("unexpected C# assemblies: {}", names.join(", ")));
    }

    let mut images = Vec::with_capacity(names.len());
    for name in names {
        let image = files::read(&folder.join(&name), BYTE_LIMIT)?;
        images.push((name, image));
    }
    let bytes = encode(&images)?;
    fs::write(output, &bytes)
        .map_err(|error| format!("cannot write {}: {error}", output.display()))?;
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

    #[test]
    fn encodes_the_envelope_byte_for_byte() {
        let expected: &[u8] = &[
            b'W', b'R', b'K', b'D', 1, 0, 0, 0, 1, 0, 0, 0, 36, 0, 0, 0, // header
            5, 0, 0, 0, 3, 0, 0, 0, // name and image length
            b'a', b'.', b'd', b'l', b'l', 0, 0, 0, // name, padded
            b'M', b'Z', 7, 0, // image, padded
        ];
        assert_eq!(encode(&[image("a.dll", b"MZ\x07")]).unwrap(), expected);
    }

    #[test]
    fn refuses_what_the_loader_would_refuse() {
        let bad = [
            (vec![], "1 to 32 images"),
            (vec![image("a.dll", b"MZ"); 33], "1 to 32 images"),
            (vec![image(".dll", b"MZ")], "bad assembly name"),
            (vec![image("a..dll", b"MZ")], "bad assembly name"),
            (vec![image("dir/a.dll", b"MZ")], "bad assembly name"),
            (vec![image("a.dll", b"ZM")], "not an assembly"),
        ];
        for (images, reason) in bad {
            let error = encode(&images).unwrap_err();
            assert!(error.contains(reason), "expected {reason:?}, got {error:?}");
        }
    }

    #[test]
    fn refuses_an_oversized_bundle() {
        let mut large = vec![0; BYTE_LIMIT - 16];
        large[..2].copy_from_slice(b"MZ");
        let error = encode(&[("a.dll".to_owned(), large)]).unwrap_err();
        assert!(error.contains("guest limit"), "{error}");
    }
}
