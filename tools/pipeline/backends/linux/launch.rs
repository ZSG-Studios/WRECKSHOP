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

pub fn members(group: u32) -> io::Result<Vec<(u32,String)>> {
    let mut result = Vec::new();
    for item in std::fs::read_dir("/proc")? {
        let item = item?;
        let Ok(pid) = item.file_name().to_string_lossy().parse::<u32>() else { continue };
        let stat = match std::fs::read(item.path().join("stat")) {
            Ok(value) => value,
            Err(error) if error.kind() == io::ErrorKind::NotFound => continue,
            Err(error) => return Err(error),
        };
        let tail = stat.iter().rposition(|b| *b == b')').ok_or_else(|| io::Error::other("invalid process stat"))?;
        let fields = std::str::from_utf8(&stat[tail+1..]).map_err(|_| io::Error::other("invalid process metadata"))?;
        let mut fields = fields.split_whitespace();
        if fields.next() == Some("Z") { continue; }
        let pgid = fields.nth(1).and_then(|n| n.parse::<u32>().ok()).ok_or_else(|| io::Error::other("missing pgid"))?;
        if pgid != group { continue; }
        let path = match std::fs::read_link(item.path().join("exe")) {
            Ok(value) => value,
            Err(error) if error.kind() == io::ErrorKind::NotFound => continue,
            Err(error) => return Err(error),
        };
        let name = path.file_name().ok_or_else(|| io::Error::other("missing process name"))?;
        result.push((pid, name.to_string_lossy().into_owned()));
    }
    Ok(result)
}
