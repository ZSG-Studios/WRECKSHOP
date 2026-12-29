pub use crate::group::Tree;
use std::io;
use std::os::unix::process::{CommandExt, ExitStatusExt};
use std::process::{Command, ExitStatus};

unsafe extern "C" {
    fn getppid() -> i32;
    fn killpg(group: i32, signal: i32) -> i32;
}

pub fn parent_running(pid: u32) -> bool { unsafe { getppid() == pid as i32 } }
pub fn private_group(command: &mut Command) { command.process_group(0); }
pub fn hide(_: &mut Command) {}
pub fn code(status: ExitStatus) -> i32 { status.code().unwrap_or_else(|| 128 + status.signal().unwrap_or(1)) }

pub fn group_alive(pid: u32) -> io::Result<bool> {
    if pid <= 1 || pid > i32::MAX as u32 { return Err(io::Error::other("invalid owned process group")); }
    if unsafe { killpg(pid as i32, 0) } == 0 { return Ok(true); }
    let error = io::Error::last_os_error();
    if error.raw_os_error() == Some(3) { return Ok(false); }
    Err(error)
}

pub fn stop_group(pid: u32) -> io::Result<()> {
    if pid <= 1 || pid > i32::MAX as u32 { return Err(io::Error::other("invalid private process group")); }
    if unsafe { killpg(pid as i32, 9) } == 0 { return Ok(()); }
    let error = io::Error::last_os_error();
    if error.raw_os_error() == Some(3) { return Ok(()); }
    Err(error)
}

#[link(name = "proc")]
unsafe extern "C" {
    fn proc_listpids(kind: u32, info: u32, buffer: *mut std::ffi::c_void, size: i32) -> i32;
    fn proc_pidpath(pid: i32, path: *mut std::ffi::c_void, size: u32) -> i32;
}

pub fn members(group: u32) -> io::Result<Vec<(u32, String)>> {
    let mut ids = vec![0i32; 4096];
    let bytes = (ids.len() * size_of::<i32>()) as i32;
    // PROC_PGRP_ONLY enumerates only the group created for this command.
    let used = unsafe { proc_listpids(2, group, ids.as_mut_ptr().cast(), bytes) };
    if used < 0 || used >= bytes || used % 4 != 0 { return Err(io::Error::other("incomplete group census")); }
    let mut result = Vec::new();
    for &pid in &ids[..used as usize / 4] {
        if pid <= 0 { continue; }
        let mut buf = [0u8; 4096];
        let len = unsafe { proc_pidpath(pid, buf.as_mut_ptr().cast(), buf.len() as u32) };
        if len <= 0 {
            let error = io::Error::last_os_error();
            if error.raw_os_error() == Some(3) { continue; }
            return Err(error);
        }
        let path = String::from_utf8_lossy(&buf[..len as usize]);
        let name = std::path::Path::new(path.trim_end_matches('\0')).file_name().ok_or_else(|| io::Error::other("missing process name"))?;
        result.push((pid as u32, name.to_string_lossy().into_owned()));
    }
    Ok(result)
}
