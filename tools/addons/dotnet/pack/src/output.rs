//! Writes a new output file. Used by the writers only, never by the checks.

use std::{
    fs::{self, File},
    io::{self, Write as _},
    path::Path,
};

use crate::Result;

/// Writes `bytes` to a file that must not exist yet, and removes it again if
/// writing fails. A file that was already there is left as it is.
pub fn create(path: &Path, bytes: &[u8]) -> Result<()> {
    create_with(path, |file| file.write_all(bytes))
}

fn create_with(path: &Path, write: impl FnOnce(&mut File) -> io::Result<()>) -> Result<()> {
    let fail = |error: io::Error| format!("cannot write {}: {error}", path.display());
    let mut file = File::create_new(path).map_err(fail)?;
    let written = write(&mut file);
    drop(file);
    written.map_err(|error| {
        // The write error is the one to report, and this run created the file.
        let _ = fs::remove_file(path);
        fail(error)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    include!("tests/output/removes_only_the_failed_output_it_created.rs");
}
