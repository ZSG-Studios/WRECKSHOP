//! Optional Windows observations from the Host and its original Child handle.
//! The process clock is independent of the worker protocol and authority journal.

use serde_json::json;
use std::{
    fs::File,
    io::{self, Write},
    os::windows::io::{AsRawHandle, RawHandle},
    path::{Path, PathBuf},
    process::{self, Child},
    sync::atomic::{AtomicU64, Ordering},
};

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct FileTime {
    low: u32,
    high: u32,
}

impl FileTime {
    fn ticks(self) -> u64 {
        (u64::from(self.high) << 32) | u64::from(self.low)
    }
}

#[link(name = "kernel32")]
unsafe extern "system" {
    fn GetCurrentProcess() -> RawHandle;
    fn GetProcessTimes(
        process: RawHandle,
        created: *mut FileTime,
        exited: *mut FileTime,
        kernel: *mut FileTime,
        user: *mut FileTime,
    ) -> i32;
}

// Never reopen a PID. The child stays borrowed for the duration of the query.
fn times(child: Option<&Child>) -> Option<(FileTime, FileTime)> {
    let handle = match child {
        Some(child) => child.as_raw_handle(),
        // SAFETY: The current-process pseudo handle is borrowed and never closed.
        None => unsafe { GetCurrentProcess() },
    };
    let [mut created, mut exited, mut kernel, mut user] = [FileTime::default(); 4];
    // SAFETY: The process handle remains valid and all four FILETIME outputs
    // are distinct writable values. Only read the exit time after a real exit.
    let ok = unsafe { GetProcessTimes(handle, &mut created, &mut exited, &mut kernel, &mut user) };
    (ok != 0 && created.ticks() != 0).then_some((created, exited))
}

const MAX_EXACT_INTEGER: u64 = (1 << 53) - 1;

fn next_sequence() -> Option<u64> {
    static NEXT: AtomicU64 = AtomicU64::new(1);
    NEXT.fetch_update(Ordering::Relaxed, Ordering::Relaxed, |n| {
        (n <= MAX_EXACT_INTEGER).then_some(n + 1)
    })
    .ok()
}

fn unavailable(incarnation: u64) {
    let _ = writeln!(
        io::stderr().lock(),
        "worker_lifetime_unavailable incarnation={incarnation}"
    );
}

pub(super) struct Observation {
    file: File,
    leaf: String,
    parent_pid: u32,
    parent_birth: u64,
    pid: u32,
    birth: u64,
    incarnation: u64,
}

impl Observation {
    pub(super) fn start(base: &Path, incarnation: u64, child: &Child) -> Option<Self> {
        let observation = Self::birth(base, incarnation, child);
        if observation.is_none() {
            unavailable(incarnation);
        }
        observation
    }

    fn birth(base: &Path, incarnation: u64, child: &Child) -> Option<Self> {
        let parent_birth = times(None)?.0.ticks();
        let birth = times(Some(child))?.0.ticks();
        if birth < parent_birth || !(1..=MAX_EXACT_INTEGER).contains(&incarnation) {
            return None;
        }
        let start_sequence = next_sequence()?;
        let mut path = base.as_os_str().to_owned();
        path.push(format!(".lifetime-{incarnation}.jsonl"));
        let path = PathBuf::from(path);
        let mut observation = Self {
            leaf: path.file_name()?.to_str()?.to_owned(),
            file: File::create_new(&path).ok()?,
            parent_pid: process::id(),
            parent_birth,
            pid: child.id(),
            birth,
            incarnation,
        };
        // Publish the original handle observation before Ready. Keep the same
        // file open so retirement only appends to the pre-Bound record.
        let mut start = observation.identity();
        start["event"] = json!("started");
        start["startSequence"] = json!(start_sequence);
        start["startedRef"] = json!(format!("{}#1", observation.leaf));
        Self::write_record(&mut observation.file, &start).ok()?;
        Some(observation)
    }

    pub(super) fn finish(mut self, child: &mut Child) {
        // Normal shutdown and lost workers both pass here after the supervisor's
        // existing retirement. No wait, recovery decision or inferred status.
        let Some((exited, code, sequence)) = self.exit(child) else {
            return unavailable(self.incarnation);
        };
        if self.publish(exited, code, sequence).is_err() {
            unavailable(self.incarnation);
        }
    }

    fn exit(&self, child: &mut Child) -> Option<(u64, i32, u64)> {
        let code = child.try_wait().ok().flatten()?.code()?;
        let (created, exited) = times(Some(child))?;
        let exited = exited.ticks();
        if child.id() != self.pid || created.ticks() != self.birth || exited <= self.birth {
            return None;
        }
        Some((exited, code, next_sequence()?))
    }

    fn identity(&self) -> serde_json::Value {
        // FILETIME values are decimal strings to preserve every 100 ns tick.
        json!({
            "schema": 1,
            "sourceId": format!("windows-host-{}-{}", self.parent_pid, self.parent_birth),
            "parentPid": self.parent_pid,
            "parentBirthId": self.parent_birth.to_string(),
            "pid": self.pid,
            "birthId": self.birth.to_string(),
            "incarnation": self.incarnation,
        })
    }

    fn publish(&mut self, exited: u64, code: i32, exit_sequence: u64) -> io::Result<()> {
        let mut end = self.identity();
        end["event"] = json!("exited");
        end["exitSequence"] = json!(exit_sequence);
        end["exitedRef"] = json!(format!("{}#2", self.leaf));
        end["exited"] = json!(exited.to_string());
        end["exitCode"] = json!(code);
        Self::write_record(&mut self.file, &end)
    }

    pub(super) fn write_record(
        output: &mut impl Write,
        row: &serde_json::Value,
    ) -> io::Result<()> {
        // Assemble the LF-terminated row before the write. A short write
        // leaves incomplete evidence and must not be followed by another row.
        let record = format!("{row}\n");
        if output.write(record.as_bytes())? != record.len() {
            return Err(io::Error::new(
                io::ErrorKind::WriteZero,
                "short worker lifetime record write",
            ));
        }
        output.flush()
    }
}
