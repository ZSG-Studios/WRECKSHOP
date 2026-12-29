//! Current-user private regular-file adapter. No shell, command decoding or path discovery.
use std::{fs::{self, File, OpenOptions}, io::{self, Read, Write}, os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt}, path::{Component, Path}};
unsafe extern "C" { fn geteuid() -> u32; }
fn refused() -> io::Error { io::Error::other("private file operation refused; evidence preserved") }
fn ordinary(path: &Path, absent: bool) -> io::Result<()> {
    if !path.is_absolute() || path.components().any(|p| matches!(p, Component::ParentDir)) { return Err(refused()); }
    for part in path.ancestors() {
        if absent && part == path { continue; }
        let m = fs::symlink_metadata(part)?;
        if m.file_type().is_symlink() { return Err(refused()); }
    }
    Ok(())
}
fn private(path: &Path, directory: bool) -> io::Result<fs::Metadata> {
    ordinary(path, false)?;
    let m = fs::symlink_metadata(path)?;
    // uid comes from this process, never a requested account or caller-supplied identity.
    if m.uid() != unsafe { geteuid() } || m.is_dir() != directory || (!directory && !m.is_file()) ||
        m.mode() & 0o7777 != if directory { 0o700 } else { 0o600 } || (!directory && m.nlink() != 1) { return Err(refused()); }
    Ok(m)
}
fn parent(path: &Path) -> io::Result<()> { private(path.parent().ok_or_else(refused)?, true).map(|_| ()) }
fn opened(path: &Path, file: &File, original: &fs::Metadata) -> io::Result<()> {
    let m = file.metadata()?;
    if m.dev() != original.dev() || m.ino() != original.ino() || m.uid() != unsafe { geteuid() } ||
       !m.is_file() || m.nlink() != 1 || m.mode() & 0o7777 != 0o600 { return Err(refused()); }
    let now = private(path, false)?;
    if now.dev() != m.dev() || now.ino() != m.ino() { return Err(refused()); }
    Ok(())
}
pub(super) fn operation(path: &Path, mode: &str, bytes: &[u8]) -> io::Result<Vec<u8>> {
    #[cfg(target_os = "macos")]
    return Err(io::Error::other("native macOS private ACL adapter not qualified"));
    if bytes.len() > 4096 { return Err(refused()); }
    match mode {
        "directory" => {
            ordinary(path, true)?;
            use std::os::unix::fs::DirBuilderExt;
            fs::DirBuilder::new().mode(0o700).create(path)?;
            private(path, true)?;
            Ok(Vec::new())
        }
        "read" => {
            parent(path)?;
            let before = private(path, false)?;
            let mut file = OpenOptions::new().read(true).open(path)?;
            opened(path, &file, &before)?;
            if file.metadata()?.len() > 4096 { return Err(refused()); }
            let mut result = Vec::new();
            Read::by_ref(&mut file).take(4097).read_to_end(&mut result)?;
            opened(path, &file, &before)?;
            if result.len() > 4096 { result.fill(0); return Err(refused()); }
            Ok(result)
        }
        "write" => {
            fn write_exact(path:&Path,bytes:&[u8])->io::Result<()> {
                ordinary(path,true)?;parent(path)?;
                let mut file=OpenOptions::new().write(true).create_new(true).mode(0o600).open(path)?;
                file.set_permissions(fs::Permissions::from_mode(0o600))?;
                let before=private(path,false)?;opened(path,&file,&before)?;
                file.write_all(bytes)?;file.sync_all()?;opened(path,&file,&before)
            }
            let name=path.file_name().and_then(|n|n.to_str()).ok_or_else(refused)?;
            let control=name.strip_prefix("control-").and_then(|s|s.split_once('.')).is_some_and(|(i,s)|
                i.parse::<u32>().is_ok_and(|n|(1..=10).contains(&n)&&i==n.to_string())&&matches!(s,"request"|"reply"));
            if control {
                #[cfg(target_os="linux")]
                {
                    use std::os::unix::ffi::OsStrExt;
                    unsafe extern "C" {fn renameat2(a:i32,p:*const std::ffi::c_char,b:i32,q:*const std::ffi::c_char,flags:u32)->i32;}
                    if fs::symlink_metadata(path).is_ok(){return Err(refused())}
                    let mut value=path.as_os_str().to_os_string();value.push(".pending");let pending=std::path::PathBuf::from(value);
                    write_exact(&pending,bytes)?;private(&pending,false)?;parent(path)?;ordinary(path,true)?;
                    let from=std::ffi::CString::new(pending.as_os_str().as_bytes()).map_err(|_|refused())?;
                    let to=std::ffi::CString::new(path.as_os_str().as_bytes()).map_err(|_|refused())?;
                    if unsafe{renameat2(-100,from.as_ptr(),-100,to.as_ptr(),1)}!=0{return Err(io::Error::last_os_error())}
                    private(path,false)?;
                }
                #[cfg(not(target_os="linux"))]
                return Err(refused());
            } else {write_exact(path,bytes)?;}
            Ok(Vec::new())
        }        "remove" => {
            parent(path)?;
            let before = private(path, false)?;
            let file = OpenOptions::new().read(true).open(path)?;
            opened(path, &file, &before)?;
            fs::remove_file(path)?;
            Ok(Vec::new())
        }
        "remove-directory" => { private(path,true)?; fs::remove_dir(path)?; Ok(Vec::new()) },
        _ => Err(refused()),
    }
}
pub(super) fn directory_ready(path: &Path) -> io::Result<()> {
    #[cfg(target_os = "macos")]
    return Err(io::Error::other("native macOS private ACL adapter not qualified"));
    #[cfg(not(target_os = "macos"))]
    private(path,true).map(|_|())
}
