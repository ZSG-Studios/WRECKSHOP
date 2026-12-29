use super::*;
use sha2::{Digest, Sha256};
use std::{fs::{File, OpenOptions}, io::{Read, Write}, time::SystemTime};
use std::sync::atomic::{AtomicU64, Ordering};

#[cfg(windows)]
fn linked(item: &fs::Metadata) -> bool {
    use std::os::windows::fs::MetadataExt;
    item.file_attributes() & 0x400 != 0
}
#[cfg(unix)]
fn linked(item: &fs::Metadata) -> bool { item.file_type().is_symlink() }

#[cfg(windows)]
fn single(path: &Path, _: &fs::Metadata) -> Result<bool> {
    use std::os::windows::io::AsRawHandle;
    use windows_sys::Win32::Storage::FileSystem::{GetFileInformationByHandle, BY_HANDLE_FILE_INFORMATION};
    let input = File::open(path)?;
    let mut info = std::mem::MaybeUninit::<BY_HANDLE_FILE_INFORMATION>::uninit();
    // The file owns the handle until the query returns. The API initializes info on success.
    if unsafe { GetFileInformationByHandle(input.as_raw_handle(), info.as_mut_ptr()) } == 0 {
        return Err(io::Error::last_os_error().into());
    }
    Ok(unsafe { info.assume_init() }.nNumberOfLinks == 1)
}
#[cfg(unix)]
fn single(_: &Path, item: &fs::Metadata) -> Result<bool> {
    use std::os::unix::fs::MetadataExt;
    Ok(item.nlink() == 1)
}

#[cfg(windows)]
pub fn free(path: &Path) -> Result<u64> {
    use std::os::windows::ffi::OsStrExt;
    use windows_sys::Win32::Storage::FileSystem::GetDiskFreeSpaceExW;
    let wide: Vec<u16> = path.as_os_str().encode_wide().chain([0]).collect();
    let mut bytes = 0;
    // wide is NUL-terminated. The remaining output fields are optional.
    if unsafe { GetDiskFreeSpaceExW(wide.as_ptr(), &mut bytes, std::ptr::null_mut(), std::ptr::null_mut()) } == 0 {
        return Err(io::Error::last_os_error().into());
    }
    Ok(bytes)
}
#[cfg(unix)]
pub fn free(path: &Path) -> Result<u64> {
    use std::os::unix::ffi::OsStrExt;
    let name = std::ffi::CString::new(path.as_os_str().as_bytes())?;
    let mut info = std::mem::MaybeUninit::<libc::statvfs>::uninit();
    // statvfs fills this buffer exactly on success.
    if unsafe { libc::statvfs(name.as_ptr(), info.as_mut_ptr()) } != 0 {
        return Err(io::Error::last_os_error().into());
    }
    let info = unsafe { info.assume_init() };
    Ok((info.f_bavail as u64).saturating_mul(info.f_frsize as u64))
}

pub fn exists(path: &Path) -> Result<bool> {
    match fs::symlink_metadata(path) {
        Ok(_) => Ok(true),
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(false),
        Err(error) => Err(error.into()),
    }
}

pub fn plain(path: &Path) -> Result<fs::Metadata> {
    let item = fs::symlink_metadata(path)?;
    if linked(&item) || !(item.is_dir() || item.is_file() && single(path, &item)?) {
        return Err(format!("linked or unexpected item {}", path.display()).into());
    }
    Ok(item)
}

pub fn ordinary(path: &Path, file: bool) -> Result<()> {
    for parent in path.ancestors().collect::<Vec<_>>().into_iter().rev() {
        if parent.as_os_str().is_empty() { continue; }
        require(plain(parent)?.is_file() == (file && parent == path), "unexpected validation path type")?;
    }
    Ok(())
}

pub fn mkdir(path: &Path) -> Result<()> {
    if !exists(path)? {
        let parent = path.parent().ok_or("missing parent")?;
        mkdir(parent)?;
        if let Err(error) = fs::create_dir(path) {
            if error.kind() != io::ErrorKind::AlreadyExists { return Err(error.into()); }
        }
    }
    ordinary(path, false)
}

pub fn fresh(path: &Path) -> Result<()> {
    mkdir(path.parent().ok_or("missing parent")?)?;
    fs::create_dir(path)?;
    ordinary(path, false)
}

pub fn scratch(root: &Path, spec: &Value) -> Result<PathBuf> {
    let work = PathBuf::from(field(spec, "work")?);
    require(work.starts_with(root.join(".data")) && work.components().all(|part| part != std::path::Component::ParentDir),
        "fixture must be in checkout data")?;
    ordinary(&work, false)?;
    let dir = work.join(format!("fixture-{}", nonce()));
    fresh(&dir)?;
    Ok(dir)
}

pub fn nonce() -> String {
    static NEXT: AtomicU64 = AtomicU64::new(1);
    let time = SystemTime::now().duration_since(SystemTime::UNIX_EPOCH).unwrap_or_default().as_nanos();
    format!("{:032x}", (time << 32) ^ ((std::process::id() as u128) << 16) ^ NEXT.fetch_add(1, Ordering::Relaxed) as u128)
}

fn upper_hex(bytes: [u8; 32]) -> String {
    use std::fmt::Write as _;

    let mut output = String::with_capacity(64);
    for byte in bytes {
        write!(output, "{byte:02X}").expect("writing to a String cannot fail");
    }
    output
}

pub fn digest(bytes: &[u8]) -> String { upper_hex(Sha256::digest(bytes).into()) }

pub fn hash(path: &Path) -> Result<String> {
    ordinary(path, true)?;
    let mut hasher = Sha256::new();
    let mut file = File::open(path)?;
    let mut buffer = [0; 65536];
    loop {
        let size = file.read(&mut buffer)?;
        if size == 0 { break; }
        hasher.update(&buffer[..size]);
    }
    Ok(upper_hex(hasher.finalize().into()))
}

pub fn load(path: &Path) -> Result<Value> {
    ordinary(path, true)?;
    Ok(serde_json::from_slice(&fs::read(path)?)?)
}

pub fn publish(path: &Path, value: &Value) -> Result<()> {
    let parent = path.parent().ok_or("missing record parent")?;
    ordinary(parent, false)?;
    require(!exists(path)?, "record already exists")?;
    let temp = parent.join(format!("{}.tmp", nonce()));
    let mut file = File::create_new(&temp)?;
    file.write_all(&serde_json::to_vec_pretty(value)?)?;
    file.sync_all()?;
    drop(file);
    require(!exists(path)?, "record appeared before publication")?;
    // All publishers for a slot hold its exclusive lock.
    fs::rename(temp, path)?;
    Ok(())
}

pub fn lock(path: &Path, wait: bool) -> Result<File> {
    ordinary(path.parent().ok_or("missing lock parent")?, false)?;
    if exists(path)? { ordinary(path, true)?; }
    let file = OpenOptions::new().read(true).write(true).create(true).truncate(false).open(path)?;
    ordinary(path, true)?;
    let start = Instant::now();
    loop {
        match file.try_lock() {
            Ok(()) => return Ok(file),
            Err(fs::TryLockError::WouldBlock) if wait && start.elapsed() < Duration::from_secs(3) =>
                std::thread::sleep(Duration::from_millis(50)),
            Err(error) => return Err(format!("slot lock unavailable at {}: {error}", path.display()).into())
        }
    }
}
