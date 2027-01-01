//! A suspended child belongs to the private job before its first instruction.
//! Only the job handle created for this invocation can stop descendants.
use crate::Census;
use std::ffi::c_void;
use std::io;
use std::mem::{size_of, zeroed};
use std::os::windows::ffi::OsStrExt;
use std::os::windows::io::{AsRawHandle, FromRawHandle, OwnedHandle};
use std::os::windows::process::CommandExt;
use std::path::Path;
use std::process::Command;
use std::ptr::{null, null_mut};
use std::time::{Duration, Instant};

type Handle = *mut c_void;
const NO_WINDOW: u32 = 0x0800_0000;
const SUSPENDED: u32 = 4;
const TIMEOUT: u32 = 258;

#[repr(C)]
struct Startup {
    size: u32, reserved: Handle, desktop: Handle, title: Handle,
    x: u32, y: u32, width: u32, height: u32, cols: u32, rows: u32,
    fill: u32, flags: u32, show: u16, size2: u16, reserved2: Handle,
    stdin: Handle, stdout: Handle, stderr: Handle,
}

#[repr(C)]
struct ProcessInfo { process: Handle, thread: Handle, pid: u32, tid: u32 }

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct FileTime { low: u32, high: u32 }

impl FileTime {
    fn ticks(self) -> u64 { (u64::from(self.high) << 32) | u64::from(self.low) }
}

#[repr(C)]
#[derive(Default)]
struct SystemTime {
    year: u16,
    month: u16,
    day_of_week: u16,
    day: u16,
    hour: u16,
    minute: u16,
    second: u16,
    milliseconds: u16,
}

#[link(name = "kernel32")]
unsafe extern "system" {
    fn CreateJobObjectW(attr: Handle, name: *const u16) -> Handle;
    fn SetInformationJobObject(job: Handle, kind: u32, data: Handle, length: u32) -> i32;
    fn QueryInformationJobObject(job: Handle, kind: u32, data: Handle, length: u32, used: *mut u32) -> i32;
    fn AssignProcessToJobObject(job: Handle, process: Handle) -> i32;
    fn TerminateJobObject(job: Handle, code: u32) -> i32;
    fn SetHandleInformation(handle: Handle, mask: u32, flags: u32) -> i32;
    fn CreateProcessW(app: *const u16, line: *mut u16, p: Handle, t: Handle, inherit: i32,
                      flags: u32, env: Handle, cwd: *const u16, startup: *mut Startup, info: *mut ProcessInfo) -> i32;
    fn ResumeThread(thread: Handle) -> u32;
    fn TerminateProcess(process: Handle, code: u32) -> i32;
    fn WaitForSingleObject(object: Handle, ms: u32) -> u32;
    fn GetExitCodeProcess(process: Handle, code: *mut u32) -> i32;
    fn GetProcessTimes(process: Handle, created: *mut FileTime, exited: *mut FileTime,
                       kernel: *mut FileTime, user: *mut FileTime) -> i32;
    fn FileTimeToSystemTime(file: *const FileTime, system: *mut SystemTime) -> i32;
    fn OpenProcess(access: u32, inherit: i32, pid: u32) -> Handle;
    fn QueryFullProcessImageNameW(process: Handle, flags: u32, value: *mut u16, size: *mut u32) -> i32;
}

fn checked(ok: i32) -> io::Result<()> {
    if ok == 0 { Err(io::Error::last_os_error()) } else { Ok(()) }
}

fn own(handle: Handle) -> io::Result<OwnedHandle> {
    if handle.is_null() { return Err(io::Error::last_os_error()); }
    // Every call transfers one newly created kernel handle to this owner.
    Ok(unsafe { OwnedHandle::from_raw_handle(handle) })
}

pub fn parent_running(pid: u32) -> bool {
    // One launch per supervisor. Keep the initial synchronization handle
    // through teardown so a reused PID cannot revive a cancelled operation.
    static PARENT: std::sync::OnceLock<(u32, Option<OwnedHandle>)> = std::sync::OnceLock::new();
    let (owner, handle) = PARENT.get_or_init(|| (pid, unsafe { own(OpenProcess(0x0010_0000, 0, pid)).ok() }));
    *owner == pid && handle.as_ref().is_some_and(|p| unsafe { WaitForSingleObject(p.as_raw_handle(), 0) == TIMEOUT })
}

pub fn hide(cmd: &mut Command) { cmd.creation_flags(NO_WINDOW); }

// Match CommandLineToArgvW for spaces, quotes, empty values and final backslashes.
fn quote(arg: &str) -> String {
    let mut out = String::from("\"");
    let mut slashes = 0;
    for c in arg.chars() {
        if c == '\\' { slashes += 1; continue; }
        let count = if c == '"' { slashes * 2 + 1 } else { slashes };
        out.push_str(&"\\".repeat(count));
        out.push(c);
        slashes = 0;
    }
    out.push_str(&"\\".repeat(slashes * 2));
    out.push('"');
    out
}

fn image(process: &OwnedHandle) -> io::Result<String> {
    let mut buf = vec![0u16; 32768];
    let mut len = buf.len() as u32;
    checked(unsafe { QueryFullProcessImageNameW(process.as_raw_handle(), 0, buf.as_mut_ptr(), &mut len) })?;
    let name = String::from_utf16_lossy(&buf[..len as usize]);
    Ok(Path::new(&name).file_stem().ok_or_else(|| io::Error::other("missing process name"))?
        .to_string_lossy().to_lowercase())
}

pub(super) fn census_after_image_error(
    error: io::Error,
    started: usize,
    accounting: impl FnOnce() -> io::Result<(usize, usize)>,
) -> io::Result<Census> {
    // A process can terminate between the job's PID list and its image lookup.
    // Use only a fresh empty observation of this same job, before termination.
    if matches!(error.raw_os_error(), Some(5 | 87)) {
        if let Ok((total, 0)) = accounting() {
            if total >= started {
                return Ok(Census { started: total, complete: true, remaining: Vec::new() });
            }
        }
    }
    Err(error)
}

pub(super) fn complete_process_count(header: usize, capacity: usize) -> io::Result<usize> {
    let assigned = header as u32 as usize;
    let count = header >> 32;
    if count != assigned || count > capacity {
        return Err(io::Error::other("truncated process list"));
    }
    Ok(count)
}

pub(super) fn census_members(
    ids: &[usize],
    started: usize,
    mut lookup_image: impl FnMut(u32) -> io::Result<String>,
    accounting: impl FnOnce() -> io::Result<(usize, usize)>,
) -> io::Result<Census> {
    let mut remaining = Vec::with_capacity(ids.len());
    for id in ids {
        let pid = u32::try_from(*id).map_err(|_| io::Error::other("invalid job process ID"))?;
        match lookup_image(pid) {
            Ok(name) => remaining.push(name),
            Err(error) => return census_after_image_error(error, started, accounting),
        }
    }
    Ok(Census { started, complete: true, remaining })
}

pub struct Tree {
    job: OwnedHandle,
    process: OwnedHandle,
    pid: u32,
}

impl Tree {
    pub fn start(argv: &[String], cwd: &Path, dir: &Path, deadline: Instant, _: bool,
                 writers: [io::PipeWriter; 2], parent: u32) -> io::Result<Self> {
        Self::start_inner(argv,cwd,dir,deadline,writers,parent,None)
    }

    pub fn start_steady(argv: &[String], cwd: &Path, dir: &Path, deadline: Instant,
        writers: [io::PipeWriter;2], parent:u32, nomination:crate::steady_initial::Nomination,
        capture:&str) -> io::Result<Self> {
        Self::start_inner(argv,cwd,dir,deadline,writers,parent,Some((nomination,capture)))
    }

    fn start_inner(argv:&[String],cwd:&Path,dir:&Path,deadline:Instant,
        writers:[io::PipeWriter;2],parent:u32,
        selected:Option<(crate::steady_initial::Nomination,&str)>) -> io::Result<Self> {
        use std::io::Write;
        // Ordinary stdin remains NUL. Selected stdin is a single bounded,
        // anonymous own-child bootstrap; no argv/env selector or named endpoint.
        let ordinary_stdin = if selected.is_none() {Some(std::fs::File::open("NUL")?)} else {None};
        let (selected_stdin, mut delivery) = if selected.is_some() {
            let (reader,writer)=io::pipe()?;
            checked(unsafe {SetHandleInformation(writer.as_raw_handle(),1,0)})?;
            (Some(reader),Some(writer))
        } else {(None,None)};
        let application: Vec<_> = argv[0].encode_utf16().chain([0]).collect();
        let directory: Vec<_> = cwd.as_os_str().encode_wide().chain([0]).collect();
        let command = argv.iter().map(|arg| quote(arg)).collect::<Vec<_>>().join(" ");
        let mut line: Vec<_> = command.encode_utf16().chain([0]).collect();
        // Windows x64 JOB_OBJECT_EXTENDED_LIMIT_INFORMATION, LimitFlags at byte 16.
        let mut limits = [0u64; 18];
        limits[2] = 0x2000; // JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        unsafe {
            let job = own(CreateJobObjectW(null_mut(), null()))?;
            checked(SetInformationJobObject(job.as_raw_handle(), 9, limits.as_mut_ptr().cast(), 144))?;
            let mut startup: Startup = zeroed();
            startup.size = size_of::<Startup>() as u32;
            startup.flags = 0x100;
            startup.stdin = selected_stdin.as_ref().map(|r|r.as_raw_handle()).unwrap_or_else(|| ordinary_stdin.as_ref().unwrap().as_raw_handle());
            startup.stdout = writers[0].as_raw_handle();
            startup.stderr = writers[1].as_raw_handle();
            for handle in [startup.stdin, startup.stdout, startup.stderr] {
                checked(SetHandleInformation(handle, 1, 1))?;
            }
            let mut info: ProcessInfo = zeroed();
            if crate::cancelled(dir, parent) { return Err(io::Error::other("start cancelled")); }
            if Instant::now() >= deadline { return Err(io::Error::other("start deadline")); }
            checked(CreateProcessW(application.as_ptr(), line.as_mut_ptr(), null_mut(), null_mut(), 1,
                SUSPENDED | NO_WINDOW, null_mut(), directory.as_ptr(), &mut startup, &mut info))?;
            // The suspended child now owns its copies. Only descendants may keep the pipes open.
            drop(writers);
            drop(selected_stdin);
            drop(ordinary_stdin);
            let process = own(info.process)?;
            let abort = |error: io::Error| {
                // Keep the start error. Even if termination fails, the child may have already exited.
                let _ = TerminateProcess(process.as_raw_handle(), 1);
                if WaitForSingleObject(process.as_raw_handle(), 10_000) != 0 {
                    let _ = crate::record(dir, "unresolved-child.json", &format!(
                        r#"{{"pid":{},"cleanup_failed":true}}"#, info.pid));
                }
                error
            };
            let thread = own(info.thread).map_err(&abort)?;
            checked(AssignProcessToJobObject(job.as_raw_handle(), process.as_raw_handle())).map_err(&abort)?;
            if let Some((nomination,capture))=selected {
                let [mut created,mut exited,mut kernel,mut user]=[FileTime::default();4];
                checked(GetProcessTimes(process.as_raw_handle(),&mut created,&mut exited,&mut kernel,&mut user))
                    .map_err(&abort)?;
                let message=crate::steady_initial_protocol::Delivery {nomination,pid:info.pid,
                    created:created.ticks(),supervisor:std::process::id(),native_capture:capture.into()}.encode();
                if created.ticks()==0 || message.len()>crate::steady_initial_protocol::LIMIT {
                    return Err(abort(io::Error::other("Initial Steady bootstrap bound differs")));
                }
                delivery.as_mut().unwrap().write_all(message.as_bytes()).map_err(&abort)?;
                // Writer never reaches the child. Complete bytes and EOF precede
                // ResumeThread; a child cannot wait on an open parent writer.
                drop(delivery.take());
            }
            if crate::cancelled(dir, parent) {
                return Err(abort(io::Error::other("resume cancelled")));
            }
            if Instant::now() >= deadline {
                return Err(abort(io::Error::other("resume deadline")));
            }
            if ResumeThread(thread.as_raw_handle()) == u32::MAX {
                return Err(abort(io::Error::last_os_error()));
            }
            Ok(Self { job, process, pid: info.pid })
        }
    }

    pub fn pid(&self) -> u32 { self.pid }

    pub fn observed_times(&self) -> io::Result<(u64, u64)> {
        let process = self.process.as_raw_handle();
        // GetProcessTimes leaves the exit time undefined until this child has terminated.
        match unsafe { WaitForSingleObject(process, 0) } {
            0 => {}
            TIMEOUT => return Err(io::Error::new(io::ErrorKind::WouldBlock, "test child still running")),
            _ => return Err(io::Error::last_os_error()),
        }
        let [mut created, mut exited, mut kernel, mut user] = [FileTime::default(); 4];
        checked(unsafe { GetProcessTimes(process, &mut created, &mut exited, &mut kernel, &mut user) })?;
        let (created, exited) = (created.ticks(), exited.ticks());
        if created == 0 || exited <= created {
            return Err(io::Error::new(io::ErrorKind::InvalidData, "invalid test child lifetime"));
        }
        Ok((created, exited))
    }

    pub fn observed_utc_times(&self) -> io::Result<(String, String, u64, u64)> {
        fn utc(ticks: u64) -> io::Result<String> {
            let file = FileTime { low: ticks as u32, high: (ticks >> 32) as u32 };
            let mut time = SystemTime::default();
            checked(unsafe { FileTimeToSystemTime(&file, &mut time) })?;
            Ok(format!(
                "{:04}-{:02}-{:02}T{:02}:{:02}:{:02}.{:07}Z",
                time.year, time.month, time.day, time.hour, time.minute, time.second,
                ticks % 10_000_000,
            ))
        }

        let (created, exited) = self.observed_times()?;
        Ok((utc(created)?, utc(exited)?, created, exited))
    }

    pub fn is_test_client(image: &Path, incompatible: bool) -> bool {
        image.ends_with(if incompatible { "live/client/wreckshop-client-incompatible.exe" }
                        else { "live/client/wreckshop.exe" })
    }

    pub const CRASH_CODE: i32 = 0x5753_4352; // WSCR, distinct from ordinary teardown.

    pub fn simulate_crash(&mut self) -> io::Result<()> {
        if self.poll()?.is_some() {
            return Err(io::Error::other("test child already exited"));
        }
        // Use only the original CreateProcessW handle. Termination is asynchronous,
        // so the supervisor must still observe this child's exit and compare its code.
        checked(unsafe { TerminateProcess(self.process.as_raw_handle(), Self::CRASH_CODE as u32) })
    }

    pub fn poll(&mut self) -> io::Result<Option<i32>> {
        match unsafe { WaitForSingleObject(self.process.as_raw_handle(), 0) } {
            TIMEOUT => Ok(None),
            0 => {
                let mut code = 0;
                checked(unsafe { GetExitCodeProcess(self.process.as_raw_handle(), &mut code) })?;
                Ok(Some(code as i32))
            }
            _ => Err(io::Error::last_os_error()),
        }
    }

    fn accounting(&self) -> io::Result<(usize, usize)> {
        let mut info = [0u32; 12];
        checked(unsafe { QueryInformationJobObject(self.job.as_raw_handle(), 1,
            info.as_mut_ptr().cast(), 48, null_mut()) })?;
        Ok((info[9] as usize, info[10] as usize))
    }

    pub fn census(&mut self) -> io::Result<Census> {
        let (started, active) = self.accounting()?;
        if active != 0 {
            let mut ids = vec![0usize; active + 32];
            checked(unsafe { QueryInformationJobObject(self.job.as_raw_handle(), 3, ids.as_mut_ptr().cast(),
                (ids.len() * size_of::<usize>()) as u32, null_mut()) })?;
            let count = complete_process_count(ids[0], ids.len() - 1)?;
            if count == 0 {
                let (total, active) = self.accounting()?;
                if active != 0 {
                    return Err(io::Error::other("owned job remains active after empty process list"));
                }
                if total < started {
                    return Err(io::Error::other("owned job process total regressed after empty process list"));
                }
                return Ok(Census { started: total, complete: true, remaining: Vec::new() });
            }
            return census_members(&ids[1..1+count], started, |pid| {
                if pid == self.pid {
                    image(&self.process)
                } else {
                    own(unsafe { OpenProcess(0x1000, 0, pid) })
                        .and_then(|process| image(&process))
                }
            }, || self.accounting());
        }
        Ok(Census { started, complete: true, remaining: Vec::new() })
    }

    pub fn stop(&mut self) -> io::Result<Option<usize>> {
        if self.accounting()?.1 > 0 {
            checked(unsafe { TerminateJobObject(self.job.as_raw_handle(), 1) })?;
        }
        let limit = Instant::now() + Duration::from_secs(10);
        loop {
            // Include short-lived descendants created during process enumeration.
            let (started, active) = self.accounting()?;
            if active == 0 { return Ok(Some(started)); }
            if Instant::now() >= limit { return Err(io::Error::other("owned job still active")); }
            std::thread::sleep(Duration::from_millis(10));
        }
    }
}
