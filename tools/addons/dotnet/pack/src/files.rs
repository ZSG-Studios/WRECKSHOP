//! Bounded input. Shared by the writers and the checks, which share no output code.

use std::{
    fs::{self, File},
    io::Read,
    path::Path,
};

use crate::Result;

/// Reads a whole file of at most `limit` bytes.
pub fn read(path: &Path, limit: usize) -> Result<Vec<u8>> {
    let fail = |error: std::io::Error| format!("cannot read {}: {error}", path.display());
    let mut bytes = Vec::new();
    File::open(path)
        .map_err(fail)?
        .take(limit as u64 + 1)
        .read_to_end(&mut bytes)
        .map_err(fail)?;
    if bytes.len() > limit {
        return Err(format!("{} exceeds {limit} bytes", path.display()));
    }
    Ok(bytes)
}

/// Names of the `.dll` files directly in `folder`, in ordinal order.
pub fn assemblies(folder: &Path, limit: usize) -> Result<Vec<String>> {
    let fail = |error: std::io::Error| format!("cannot list {}: {error}", folder.display());
    let mut names = Vec::new();
    for entry in fs::read_dir(folder).map_err(fail)? {
        let entry = entry.map_err(fail)?;
        let path = entry.path();
        let library = path
            .extension()
            .is_some_and(|extension| extension.eq_ignore_ascii_case("dll"));
        if !library || !entry.file_type().map_err(fail)?.is_file() {
            continue;
        }
        if names.len() == limit {
            return Err(format!(
                "{} holds more than {limit} assemblies",
                folder.display()
            ));
        }
        let name = entry
            .file_name()
            .into_string()
            .map_err(|name| format!("unreadable file name {}", name.display()))?;
        names.push(name);
    }
    names.sort_unstable();
    Ok(names)
}
