//! Bounded input. Shared by the writers and the checks, which share no output code.

use std::{
    fs::{self, File},
    io::Read,
    path::Path,
};

use crate::{Result, shown};

/// Reads a whole file of at most `limit` bytes.
pub fn read(path: &Path, limit: usize) -> Result<Vec<u8>> {
    // The file name can come from a folder listing.
    let shown_path = || shown(&path.display().to_string());
    let fail = |error: std::io::Error| format!("cannot read {}: {error}", shown_path());
    let mut bytes = Vec::new();
    File::open(path)
        .map_err(fail)?
        .take(limit as u64 + 1)
        .read_to_end(&mut bytes)
        .map_err(fail)?;
    if bytes.len() > limit {
        return Err(format!("{} exceeds {limit} bytes", shown_path()));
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
        let name = entry.file_name().into_string().map_err(|name| {
            let name = shown(&name.to_string_lossy());
            format!("unreadable file name {name}")
        })?;
        names.push(name);
    }
    names.sort_unstable();
    Ok(names)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A new folder that is removed with its contents.
    struct Folder(std::path::PathBuf);

    impl Folder {
        fn new(name: &str) -> Self {
            let folder = format!("wreckshop-pack-{name}-{}", std::process::id());
            let folder = std::env::temp_dir().join(folder);
            fs::create_dir(&folder).unwrap();
            Self(folder)
        }

        fn write(&self, name: &str) {
            fs::write(self.0.join(name), b"MZ123").unwrap();
        }
    }

    impl Drop for Folder {
        fn drop(&mut self) {
            // Removes a junction itself, never its target.
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[cfg(windows)]
    fn link(target: &Path, link: &Path) {
        // A junction needs no extra rights, unlike a symbolic link to a file.
        let output = std::process::Command::new("cmd")
            .args(["/C", "mklink", "/J"])
            .args([link, target])
            .output()
            .unwrap();
        assert!(output.status.success(), "{output:?}");
    }

    #[cfg(unix)]
    fn link(target: &Path, link: &Path) {
        std::os::unix::fs::symlink(target, link).unwrap();
    }

    include!("tests/files/read_stops_past_the_limit.rs");
    include!("tests/files/lists_no_more_than_the_limit.rs");
    include!("tests/files/skips_a_link.rs");
}
