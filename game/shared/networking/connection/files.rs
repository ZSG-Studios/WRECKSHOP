//! Private development files. Windows uses atomic, protected current-user DACL creation.
use std::{
    io::{self, Write},
    path::{Component, Path},
};
fn check(path: &Path, exists: bool) -> io::Result<()> {
    if !path.is_absolute() || path.components().any(|c| matches!(c, Component::ParentDir)) {
        return Err(io::Error::other("nonordinary credential path"));
    }
    let mut chain: Vec<_> = path.ancestors().collect();
    chain.reverse();
    for part in chain {
        if !exists && part == path {
            continue;
        }
        let meta = std::fs::symlink_metadata(part)?;
        #[cfg(windows)]
        {
            use std::os::windows::fs::MetadataExt;
            if meta.file_attributes() & 0x400 != 0 {
                return Err(io::Error::other("redirected credential path"));
            }
        }
        if meta.file_type().is_symlink() {
            return Err(io::Error::other("redirected credential path"));
        }
    }
    Ok(())
}
#[cfg(windows)]
fn operation(path: &Path, mode: &str, bytes: &[u8]) -> io::Result<Vec<u8>> {
    use std::{
        os::windows::process::CommandExt,
        process::{Command, Stdio},
    };
    check(path, mode == "read" || mode == "remove")?;
    let powershell = std::env::var_os("SystemRoot")
        .ok_or_else(|| io::Error::other("Windows system directory unavailable"))?;
    let executable = Path::new(&powershell).join("System32/WindowsPowerShell/v1.0/powershell.exe");
    let mut child = Command::new(executable)
        .args([
            "-NoProfile",
            "-NonInteractive",
            "-Command",
            include_str!("private-files.ps1"),
        ])
        .env("WRECKSHOP_PRIVATE_PATH", path)
        .env("WRECKSHOP_PRIVATE_MODE", mode)
        .creation_flags(0x08000000)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()?;
    if let Some(mut input) = child.stdin.take() {
        input.write_all(bytes)?;
    }
    let deadline = std::time::Instant::now() + std::time::Duration::from_secs(10);
    loop {
        if child.try_wait()?.is_some() {
            break;
        }
        if std::time::Instant::now() >= deadline {
            let _ = child.kill();
            let _ = child.wait();
            return Err(io::Error::other("private file helper deadline exceeded"));
        }
        std::thread::sleep(std::time::Duration::from_millis(10));
    }
    let output = child.wait_with_output()?;
    if !output.status.success() || output.stdout.len() > 4096 {
        return Err(io::Error::other(
            "private development file operation refused",
        ));
    }
    Ok(output.stdout)
}
#[cfg(not(windows))]
fn operation(_: &Path, _: &str, _: &[u8]) -> io::Result<Vec<u8>> {
    Err(io::Error::other(
        "private credential backend is not qualified on this platform",
    ))
}
pub(super) fn create_directory(path: &Path) -> io::Result<()> {
    operation(path, "directory", &[]).map(|_| ())
}
pub(super) fn write_new(path: &Path, bytes: &[u8]) -> io::Result<()> {
    operation(path, "write", bytes).map(|_| ())
}
pub(super) fn read(path: &Path) -> io::Result<Vec<u8>> {
    operation(path, "read", &[])
}
pub(super) fn remove(path: &Path) -> io::Result<()> {
    operation(path, "remove", &[]).map(|_| ())
}
