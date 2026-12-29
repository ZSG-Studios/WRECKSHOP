//! Read one system file without loading it. The WinTrust ABI and flags follow
//! PowerShell v7.2's security/nativeMethods.cs and GetSignatureFromCatalog.
//! Only this x64 Windows backend depends on the platform's WTGetSignatureInfo.
use std::ffi::{CStr, OsStr, OsString, c_void};
use std::fs::{self, OpenOptions};
use std::io;
use std::mem::{size_of, transmute};
use std::os::windows::ffi::{OsStrExt, OsStringExt};
use std::os::windows::fs::{MetadataExt, OpenOptionsExt};
use std::os::windows::io::AsRawHandle;
use std::path::{Path, PathBuf};
use std::ptr::null_mut;

type Handle = *mut c_void;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetSystemDirectoryW(buffer: *mut u16, capacity: u32) -> u32;
    fn LoadLibraryExW(name: *const u16, file: Handle, flags: u32) -> Handle;
    fn GetProcAddress(module: Handle, symbol: *const i8) -> *const c_void;
    fn FreeLibrary(module: Handle) -> i32;
}

fn wide(text: &OsStr) -> Vec<u16> {
    text.encode_wide().chain(Some(0)).collect()
}

struct Module(Handle);

impl Module {
    fn system(name: &str) -> io::Result<Self> {
        let name = wide(OsStr::new(name));
        // LOAD_LIBRARY_SEARCH_SYSTEM32. These fixed names never come from the image.
        let module = unsafe { LoadLibraryExW(name.as_ptr(), null_mut(), 0x800) };
        if module.is_null() {
            return Err(io::Error::last_os_error());
        }
        Ok(Self(module))
    }

    fn symbol(&self, name: &CStr) -> io::Result<*const c_void> {
        let address = unsafe { GetProcAddress(self.0, name.as_ptr()) };
        if address.is_null() {
            return Err(io::Error::last_os_error());
        }
        Ok(address)
    }
}

impl Drop for Module {
    fn drop(&mut self) {
        unsafe { FreeLibrary(self.0) };
    }
}

#[repr(C)]
struct SignatureInfo {
    size: u32,
    state: u32,
    kind: u32,
    signature_fields: u32,
    fields: u32,
    display_name: Handle,
    display_chars: u32,
    publisher: Handle,
    publisher_chars: u32,
    url: Handle,
    url_chars: u32,
    hash: Handle,
    hash_size: u32,
    os_binary: i32,
}

#[repr(C)]
struct TrustData {
    size: u32,
    policy: Handle,
    client: Handle,
    ui: u32,
    revocation: u32,
    choice: u32,
    subject: Handle,
    action: u32,
    state: Handle,
    url: Handle,
    flags: u32,
    context: u32,
    settings: Handle,
}

const _: () = assert!(size_of::<SignatureInfo>() == 88 && size_of::<TrustData>() == 88);
type Inspect = unsafe extern "system" fn(*const u16, Handle, u32, *mut SignatureInfo, *mut Handle, *mut Handle) -> i32;
type Verify = unsafe extern "system" fn(Handle, *mut [u32; 4], *mut TrustData) -> i32;
type FreeCert = unsafe extern "system" fn(Handle) -> i32;

fn signed_by_os(path: &Path) -> io::Result<bool> {
    // Keep exactly the inspected bytes open for reading, denying writes and deletion.
    let file = OpenOptions::new().read(true).share_mode(1).custom_flags(0x0020_0000).open(path)?;
    let meta = file.metadata()?;
    if !meta.is_file() || meta.file_attributes() & 0x400 != 0 {
        return Ok(false);
    }
    let trust = Module::system("wintrust.dll")?;
    let crypto = Module::system("crypt32.dll")?;
    // SAFETY: signatures match the named system exports, both modules stay loaded.
    let inspect: Inspect = unsafe { transmute(trust.symbol(c"WTGetSignatureInfo")?) };
    let verify: Verify = unsafe { transmute(trust.symbol(c"WinVerifyTrust")?) };
    let free_cert: FreeCert = unsafe { transmute(crypto.symbol(c"CertFreeCertificateContext")?) };
    let filename = wide(path.as_os_str());
    // Both native structs consist entirely of integers and nullable pointers.
    let mut info = SignatureInfo {
        size: size_of::<SignatureInfo>() as u32,
        ..unsafe { std::mem::zeroed() }
    };
    let (mut cert, mut state) = (null_mut(), null_mut());
    // Catalog first, embedded allowed. Require base verification and the OS classification.
    const FLAGS: u32 = 0x2000 | 0x0002 | 0x0001 | 0x1000 | 0x0800;
    let hr = unsafe { inspect(filename.as_ptr(), file.as_raw_handle(), FLAGS, &mut info, &mut cert, &mut state) };
    let valid = hr == 0 && !cert.is_null() && matches!(info.state, 5 | 6)
        && matches!(info.kind, 1 | 2) && info.os_binary == 1;
    if !state.is_null() {
        // WINTRUST_ACTION_GENERIC_VERIFY_V2, WTD_UI_NONE, WTD_CHOICE_BLOB, WTD_STATEACTION_CLOSE.
        let mut action = [0x00aa_c56b, 0x11d0_cd44, 0xc000_c28c, 0xee95_c24f];
        let mut close = TrustData {
            size: size_of::<TrustData>() as u32, ui: 2, choice: 3, action: 2, state,
            ..unsafe { std::mem::zeroed() }
        };
        unsafe { verify(null_mut(), &mut action, &mut close) };
    }
    if !cert.is_null() {
        unsafe { free_cert(cert) };
    }
    if hr < 0 {
        return Err(io::Error::other(format!("WinTrust failed ({hr:#x})")));
    }
    Ok(valid)
}

fn main() -> io::Result<()> {
    let mut args = std::env::args_os().skip(1);
    let expected = PathBuf::from(args.next().ok_or_else(|| io::Error::other("missing system folder"))?);
    let name = args.next().and_then(|s| s.into_string().ok()).ok_or_else(|| io::Error::other("missing DLL"))?;
    if args.next().is_some() || !name.ends_with(".dll") || name.starts_with('.')
        || !name.bytes().all(|b| b.is_ascii_alphanumeric() || b"._-".contains(&b))
    {
        return Err(io::Error::other("invalid system DLL name"));
    }
    let mut buffer = [0u16; 32768];
    let n = unsafe { GetSystemDirectoryW(buffer.as_mut_ptr(), buffer.len() as u32) } as usize;
    if n == 0 || n >= buffer.len() {
        return Err(io::Error::other("cannot read the system directory"));
    }
    let actual = PathBuf::from(OsString::from_wide(&buffer[..n]));
    if !expected.is_absolute() || fs::canonicalize(expected)? != fs::canonicalize(&actual)? {
        return Err(io::Error::other("system directory mismatch"));
    }
    println!("{}", if signed_by_os(&actual.join(name))? { "os" } else { "other" });
    Ok(())
}
