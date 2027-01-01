use std::ffi::c_void;
use std::fs::OpenOptions;
use std::io::{self, Write};
use std::mem::{offset_of, size_of};
use std::os::windows::ffi::OsStrExt;
use std::os::windows::fs::OpenOptionsExt;
use std::os::windows::io::{AsRawHandle, RawHandle};
use std::path::Path;
use std::ptr;
use std::thread;
use std::time::{Duration, Instant};

const GENERIC_WRITE: u32 = 0x4000_0000;
const DELETE: u32 = 0x0001_0000;
const FILE_RENAME_INFO_EX: i32 = 22;
const REPLACE_IF_EXISTS: u32 = 1;
const POSIX_SEMANTICS: u32 = 2;
const ERROR_SHARING_VIOLATION: i32 = 32;

#[repr(C)]
struct RenameInfo {
    flags: u32,
    root_directory: RawHandle,
    name_bytes: u32,
    name: [u16; 1],
}

#[link(name = "kernel32")]
unsafe extern "system" {
    fn SetFileInformationByHandle(handle: RawHandle, class: i32, info: *const c_void, size: u32) -> i32;
}

pub(super) fn replace_snapshot(dir: &Path, body: &str) -> io::Result<()> {
    let pending = dir.join(".streams.pending");
    let target = dir.join("streams.json");
    let mut name: Vec<u16> = target.as_os_str().encode_wide().collect();
    if name.contains(&0) || name.len() > 32_767 {
        return Err(io::Error::new(io::ErrorKind::InvalidInput, "invalid stream snapshot path"));
    }
    let name_bytes = (name.len() * size_of::<u16>()) as u32;
    name.push(0);
    let size = offset_of!(RenameInfo, name) + name.len() * size_of::<u16>();
    let mut buffer = vec![0_usize; size.div_ceil(size_of::<usize>())];
    let info = buffer.as_mut_ptr().cast::<RenameInfo>();
    // The buffer has pointer alignment and room for the header and full UTF-16 name.
    unsafe {
        ptr::addr_of_mut!((*info).flags).write(REPLACE_IF_EXISTS | POSIX_SEMANTICS);
        ptr::addr_of_mut!((*info).root_directory).write(ptr::null_mut());
        ptr::addr_of_mut!((*info).name_bytes).write(name_bytes);
        ptr::copy_nonoverlapping(name.as_ptr(), ptr::addr_of_mut!((*info).name).cast::<u16>(), name.len());
    }

    // Rename through the create-new handle. Readers of the old snapshot keep its
    // bytes, and new readers see the flushed replacement once it is published.
    let mut file = OpenOptions::new().write(true).create_new(true)
        .access_mode(GENERIC_WRITE | DELETE).open(pending)?;
    writeln!(file, "{body}")?;
    file.flush()?;
    let until = Instant::now() + Duration::from_millis(100);
    loop {
        // The handle and initialized buffer remain live for the synchronous call.
        if unsafe { SetFileInformationByHandle(file.as_raw_handle(), FILE_RENAME_INFO_EX, info.cast(), size as u32) } != 0 {
            return Ok(());
        }
        let error = io::Error::last_os_error();
        let contended = error.kind() == io::ErrorKind::PermissionDenied ||
            error.raw_os_error() == Some(ERROR_SHARING_VIOLATION);
        if !contended || Instant::now() >= until {
            return Err(error);
        }
        thread::sleep(Duration::from_millis(2));
    }
}
