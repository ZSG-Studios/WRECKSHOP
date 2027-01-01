//! Windows fixed-leaf IO. Ordinary read handles, no permissions or settings changes.
#[cfg(feature = "server")]
use std::{io::Write, os::windows::ffi::OsStrExt};
use std::{
    fs::{File, OpenOptions},
    os::windows::{
        fs::{MetadataExt, OpenOptionsExt},
        io::AsRawHandle,
    },
    path::Path,
};
const REPARSE: u32 = 0x400;
pub(in crate::runtime::launch) const OPEN_REPARSE: u32 = 0x00200000;
const BACKUP: u32 = 0x02000000;
#[repr(C)]
struct Info {
    attributes: u32,
    created: [u32; 2],
    accessed: [u32; 2],
    written: [u32; 2],
    volume: u32,
    size_high: u32,
    size_low: u32,
    links: u32,
    index_high: u32,
    index_low: u32,
}
#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetFileInformationByHandle(handle: *mut std::ffi::c_void, info: *mut Info) -> i32;
    #[cfg(feature = "server")]
    fn SetFileInformationByHandle(
        handle: *mut std::ffi::c_void,
        class: u32,
        info: *mut std::ffi::c_void,
        size: u32,
    ) -> i32;
}
pub(in crate::runtime::launch) fn ordinary(
    file: &File,
    dir: bool,
    single: bool,
) -> Result<(), String> {
    let m = file
        .metadata()
        .map_err(|_| "managed metadata unavailable")?;
    if m.file_attributes() & REPARSE != 0 || m.is_dir() != dir || (!dir && !m.is_file()) {
        return Err("managed entry is not ordinary".into());
    }
    if single {
        let mut info = std::mem::MaybeUninit::<Info>::uninit();
        let ok = unsafe { GetFileInformationByHandle(file.as_raw_handle(), info.as_mut_ptr()) };
        if ok == 0 || unsafe { info.assume_init() }.links != 1 {
            return Err("managed fixture has an unknown alias".into());
        }
    }
    Ok(())
}
pub(in crate::runtime::launch) struct Leases {
    _directories: Vec<File>,
    pub(in crate::runtime::launch) files: Vec<File>,
}
impl Leases {
    pub(in crate::runtime::launch) fn new() -> Self {
        Self {
            _directories: Vec::new(),
            files: Vec::new(),
        }
    }
    pub(in crate::runtime::launch) fn ancestors(&mut self, path: &Path) -> Result<(), String> {
        if !path.is_absolute() || path.to_string_lossy().starts_with("\\\\") {
            return Err("managed path is not local absolute".into());
        }
        let mut chain: Vec<_> = path.ancestors().collect();
        chain.reverse();
        for dir in chain {
            let f = OpenOptions::new()
                .read(true)
                .share_mode(3)
                .custom_flags(OPEN_REPARSE | BACKUP)
                .open(dir)
                .map_err(|_| "managed ancestor unavailable")?;
            ordinary(&f, true, false)?;
            self._directories.push(f);
        }
        Ok(())
    }
    #[cfg(feature = "gameplay-trial")]
    pub(in crate::runtime::launch) fn file(
        &mut self,
        path: &Path,
        single: bool,
    ) -> Result<File, String> {
        self.ancestors(path.parent().ok_or("managed file parent missing")?)?;
        let f = OpenOptions::new()
            .read(true)
            .share_mode(1)
            .custom_flags(OPEN_REPARSE)
            .open(path)
            .map_err(|_| "managed immutable file unavailable")?;
        ordinary(&f, false, single)?;
        self.files
            .push(f.try_clone().map_err(|_| "managed lease unavailable")?);
        Ok(f)
    }
}
#[cfg(feature = "server")]
#[repr(C)]
struct Rename {
    replace: u8,
    root: *mut std::ffi::c_void,
    length: u32,
    name: [u16; 1],
}
#[cfg(all(feature = "server", feature = "gameplay-trial"))]
pub(in crate::runtime::launch) fn publish(root: &Path, b: &[u8; 512]) -> Result<(), String> {
    let pending = root.join("game-acceptance.pending");
    let final_path = root.join("game-acceptance.bin");
    // Create only our new fixed pending leaf, with ordinary read/write/delete
    // access needed for its handle-relative terminal rename. No ACL changes.
    let mut f = OpenOptions::new()
        .write(true)
        .create_new(true)
        .access_mode(0xC0010000)
        .share_mode(1)
        .custom_flags(OPEN_REPARSE)
        .open(&pending)
        .map_err(|_| "result pending already exists or unavailable")?;
    ordinary(&f, false, true)?;
    f.write_all(b).map_err(|_| "result write incomplete")?;
    f.sync_all().map_err(|_| "result flush failed")?;
    let name: Vec<u16> = final_path.as_os_str().encode_wide().collect();
    let offset = std::mem::offset_of!(Rename, name);
    let size = offset
        .checked_add(name.len().checked_mul(2).ok_or("result name overflow")?)
        // The Win32 destination is NUL-terminated; FileNameLength excludes it.
        .and_then(|size| size.checked_add(2))
        .ok_or("result name overflow")?;
    let mut buffer = vec![0u64; size.div_ceil(8)];
    let raw = buffer.as_mut_ptr().cast::<Rename>();
    // Aligned storage covers the exact variable-length Windows structure. The
    // source is this still-held, non-reparse, single-link newly-created handle;
    // destination is the fixed managed leaf and replacement is explicitly false.
    let ok = unsafe {
        (*raw).replace = 0;
        (*raw).root = std::ptr::null_mut();
        (*raw).length = (name.len() * 2) as u32;
        std::ptr::copy_nonoverlapping(
            name.as_ptr(),
            buffer.as_mut_ptr().cast::<u8>().add(offset).cast::<u16>(),
            name.len(),
        );
        SetFileInformationByHandle(
            f.as_raw_handle(),
            3,
            buffer.as_mut_ptr().cast(),
            u32::try_from(size).map_err(|_| "result name too long")?,
        )
    };
    if ok == 0 {
        return Err("result exists or handle rename failed".into());
    }
    drop(f);
    Ok(())
}
#[cfg(feature = "server")]
pub(in crate::runtime::launch) fn publish_full(root: &Path, b: &[u8]) -> Result<(), String> {
    if b.is_empty() || b.len() > 4096 {
        return Err("Full result bound differs".into());
    }
    let pending = root.join("full-display-result.pending");
    let final_path = root.join("full-display-result.json");
    // Create only our new fixed pending leaf, with ordinary read/write/delete
    // access needed for its handle-relative terminal rename. No ACL changes.
    let mut f = OpenOptions::new()
        .write(true)
        .create_new(true)
        .access_mode(0xC0010000)
        .share_mode(1)
        .custom_flags(OPEN_REPARSE)
        .open(&pending)
        .map_err(|_| "result pending already exists or unavailable")?;
    ordinary(&f, false, true)?;
    f.write_all(b).map_err(|_| "result write incomplete")?;
    f.sync_all().map_err(|_| "result flush failed")?;
    let name: Vec<u16> = final_path.as_os_str().encode_wide().collect();
    let offset = std::mem::offset_of!(Rename, name);
    let size = offset
        .checked_add(name.len().checked_mul(2).ok_or("result name overflow")?)
        // The Win32 destination is NUL-terminated; FileNameLength excludes it.
        .and_then(|size| size.checked_add(2))
        .ok_or("result name overflow")?;
    let mut buffer = vec![0u64; size.div_ceil(8)];
    let raw = buffer.as_mut_ptr().cast::<Rename>();
    // Aligned storage covers the exact variable-length Windows structure. The
    // source is this still-held, non-reparse, single-link newly-created handle;
    // destination is the fixed managed leaf and replacement is explicitly false.
    let ok = unsafe {
        (*raw).replace = 0;
        (*raw).root = std::ptr::null_mut();
        (*raw).length = (name.len() * 2) as u32;
        std::ptr::copy_nonoverlapping(
            name.as_ptr(),
            buffer.as_mut_ptr().cast::<u8>().add(offset).cast::<u16>(),
            name.len(),
        );
        SetFileInformationByHandle(
            f.as_raw_handle(),
            3,
            buffer.as_mut_ptr().cast(),
            u32::try_from(size).map_err(|_| "result name too long")?,
        )
    };
    if ok == 0 {
        return Err("result exists or handle rename failed".into());
    }
    drop(f);
    Ok(())
}
// Source-only ordinary Full publication readiness. Same existing immutable-open
// flags/checks; ONLY the publisher's sharing interval is pending, with no consumed
// request and no new deadline. Other errors remain errors. Root leases stay held.
#[cfg(feature = "server")]
impl Leases {
    pub(in crate::runtime::launch) fn full_ready_file(
        &mut self,
        path: &Path,
    ) -> Result<Option<File>, String> {
        let before = self._directories.len();
        self.ancestors(path.parent().ok_or("managed file parent missing")?)?;
        let file = match OpenOptions::new()
            .read(true)
            .share_mode(1)
            .custom_flags(OPEN_REPARSE)
            .open(path)
        {
            Ok(file) => file,
            Err(e) if e.raw_os_error() == Some(32) => {
                self._directories.truncate(before);
                return Ok(None);
            }
            Err(_) => return Err("managed immutable file unavailable".into()),
        };
        ordinary(&file, false, true)?;
        self.files
            .push(file.try_clone().map_err(|_| "managed lease unavailable")?);
        Ok(Some(file))
    }
}
