//! Windows fixed-leaf IO. Ordinary read handles, no permissions or settings changes.
use sha2::{Digest, Sha256};
use std::os::windows::ffi::OsStrExt;
use std::{
    fs::{self, File, OpenOptions},
    io::{Read, Seek, SeekFrom, Write},
    os::windows::{
        fs::{MetadataExt, OpenOptionsExt},
        io::AsRawHandle,
    },
    path::{Path, PathBuf},
};
#[path = "fixture_owned.rs"]
mod owned;
pub(super) use owned::{Leases, publish};
use owned::{OPEN_REPARSE, ordinary};
pub(super) fn bytes(path: &Path, leases: &mut Leases) -> Result<[u8; 512], String> {
    let mut f = leases.file(path, true)?;
    if f.metadata().map_err(|_| "managed record metadata")?.len() != 512 {
        return Err("managed record length differs".into());
    }
    let mut b = [0; 512];
    f.read_exact(&mut b)
        .map_err(|_| "managed record incomplete")?;
    Ok(b)
}
pub(super) fn digest(path: &Path, leases: &mut Leases) -> Result<[u8; 32], String> {
    let mut f = leases.file(path, false)?;
    let mut sha = Sha256::new();
    let mut b = [0; 65536];
    loop {
        let n = f.read(&mut b).map_err(|_| "public artifact read failed")?;
        if n == 0 {
            break;
        }
        sha.update(&b[..n]);
    }
    Ok(sha.finalize().into())
}
pub(super) fn native(
    path: &Path,
    source: super::fixture::NativeFact,
    leases: &mut Leases,
) -> Result<(), String> {
    leases.ancestors(path.parent().ok_or("native parent missing")?)?;
    let mut f = OpenOptions::new()
        .read(true)
        .share_mode(3)
        .custom_flags(OPEN_REPARSE)
        .open(path)
        .map_err(|_| "native capture unavailable")?;
    ordinary(&f, false, true)?;
    let length = source.byte_length.get();
    let end = source
        .byte_offset
        .checked_add(length)
        .ok_or("native locator overflow")?;
    if source.byte_offset == 0
        || length > 8192
        || end > f.metadata().map_err(|_| "native length unavailable")?.len()
    {
        return Err("native row range differs".into());
    }
    let mut header = Vec::new();
    for _ in 0..4096 {
        let mut v = [0];
        f.read_exact(&mut v)
            .map_err(|_| "native header incomplete")?;
        header.push(v[0]);
        if v[0] == 10 {
            break;
        }
    }
    if header.last() != Some(&10) || source.byte_offset < header.len() as u64 {
        return Err("native header/row boundary differs".into());
    }
    f.seek(SeekFrom::Start(source.byte_offset - 1))
        .map_err(|_| "native seek failed")?;
    let mut boundary = [0];
    f.read_exact(&mut boundary)
        .map_err(|_| "native boundary unavailable")?;
    if boundary != [10] {
        return Err("native row is not aligned".into());
    }
    let mut row = vec![0; length as usize];
    f.read_exact(&mut row)
        .map_err(|_| "native row incomplete")?;
    if row.last() != Some(&10)
        || row.iter().filter(|&&b| b == 10).count() != 1
        || <[u8; 32]>::from(Sha256::digest(&row)) != source.row_sha256
    {
        return Err("native row framing/digest differs".into());
    }
    super::native::verify(&header, &row, source.source)
}
pub(super) fn workspace(
    mode: crate::runtime::launch::gameplay::Mode,
) -> Result<(PathBuf, PathBuf), String> {
    let cwd = std::env::current_dir().map_err(|_| "staged cwd unavailable")?;
    workspace_at(&cwd, mode)
}
fn workspace_at(
    cwd: &Path,
    mode: crate::runtime::launch::gameplay::Mode,
) -> Result<(PathBuf, PathBuf), String> {
    if cwd.file_name() != Some(std::ffi::OsStr::new("movement"))
        || cwd.parent().and_then(Path::file_name) != Some(std::ffi::OsStr::new("stage"))
    {
        return Err("selected cwd is not staged movement".into());
    }
    let root = cwd
        .parent()
        .and_then(Path::parent)
        .ok_or("managed run missing")?
        .to_path_buf();
    let label = match mode {
        crate::runtime::launch::gameplay::Mode::Zero => "-gameplay-zero",
        crate::runtime::launch::gameplay::Mode::Impaired => "-gameplay-impaired",
    };
    let name = root
        .file_name()
        .and_then(|v| v.to_str())
        .ok_or("managed run name unavailable")?;
    let prefix = name.strip_suffix(label).ok_or("managed run mode differs")?;
    let b = prefix.as_bytes();
    if b.len() < 19
        || !b[..19].iter().enumerate().all(|(i, &v)| {
            if [4, 7, 13, 16].contains(&i) {
                v == b'-'
            } else if i == 10 {
                v == b'_'
            } else {
                v.is_ascii_digit()
            }
        })
        || (b.len() > 19
            && (b.len() < 22 || b[19] != b'_' || !b[20..].iter().all(u8::is_ascii_digit)))
    {
        return Err("managed run name differs".into());
    }
    let mut repo = root.clone();
    for expected in ["multiplayer", "movement", "experiences", "testing", ".data"] {
        repo = repo
            .parent()
            .ok_or("managed ancestry missing")?
            .to_path_buf();
        if repo.file_name() != Some(std::ffi::OsStr::new(expected)) {
            return Err("managed run ancestry differs".into());
        }
    }
    let repo = repo
        .parent()
        .ok_or("managed repository missing")?
        .to_path_buf();
    Ok((root, repo))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::runtime::launch::gameplay::Mode;

    fn staged_run() -> &'static Path {
        Path::new(
            r"D:\Synthetic\WRECKSHOP\.data\testing\experiences\movement\multiplayer\2026-12-29_02-00-00-gameplay-zero\stage\movement",
        )
    }

    fn ordinary_and_unstaged_runs() -> [&'static Path; 2] {
        [
            Path::new(r"D:\Synthetic\WRECKSHOP"),
            Path::new(
                r"D:\Synthetic\WRECKSHOP\.data\testing\elsewhere\2026-12-29_02-00-00-gameplay-zero\stage\movement",
            ),
        ]
    }

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_files/client-exact-staged-run-and-mode-are-required.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_files/server-exact-staged-run-and-mode-are-required.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_files/incompatible-client-exact-staged-run-and-mode-are-required.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_files/client-ordinary-and-unstaged-workspaces-cannot-select.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_files/server-ordinary-and-unstaged-workspaces-cannot-select.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_files/incompatible-client-ordinary-and-unstaged-workspaces-cannot-select.rs");
}
