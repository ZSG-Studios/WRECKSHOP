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

    #[test]
    fn removes_only_the_failed_output_it_created() {
        let folder =
            std::env::temp_dir().join(format!("wreckshop-pack-output-{}", std::process::id()));
        fs::create_dir(&folder).unwrap();
        let partial = |file: &mut File| {
            file.write_all(b"half")?;
            Err(io::Error::other("disk full"))
        };

        let new = folder.join("new");
        let error = create_with(&new, partial).unwrap_err();
        assert!(error.contains("disk full"), "{error}");
        assert!(!new.exists());

        let old = folder.join("old");
        fs::write(&old, b"kept").unwrap();
        create(&old, b"other").unwrap_err();
        assert_eq!(fs::read(&old).unwrap(), b"kept");
        fs::remove_dir_all(&folder).unwrap();
    }
}
