//! Keeps reviewed role inputs unchanged while the launcher reuses one full
//! verification. A held file denies write and delete sharing. A watched tree
//! stays signalled after any change, including an added file. The launcher owns
//! the list and the verdict; this process only holds and answers.
use std::ffi::c_void;
use std::fs::{File, OpenOptions};
use std::io::{self, BufRead, Write};
use std::os::windows::ffi::OsStrExt;
use std::os::windows::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::sync::mpsc::{Receiver, RecvTimeoutError};
use std::time::{Duration, Instant};

const SHARE_READ: u32 = 1;
const SHARE_WRITE: u32 = 2;
const OPEN_REPARSE_POINT: u32 = 0x0020_0000;
const BACKUP_SEMANTICS: u32 = 0x0200_0000;
// File name, directory name, attributes, size, last write, creation, security.
const CHANGES: u32 = 0x1 | 0x2 | 0x4 | 0x8 | 0x10 | 0x40 | 0x100;
const TIMEOUT: u32 = 258;
const INVALID: isize = -1;

#[link(name = "kernel32")]
unsafe extern "system" {
    fn FindFirstChangeNotificationW(path: *const u16, subtree: i32, filter: u32) -> *mut c_void;
    fn FindCloseChangeNotification(handle: *mut c_void) -> i32;
    fn WaitForSingleObject(object: *mut c_void, ms: u32) -> u32;
}

struct Watch(*mut c_void);

impl Watch {
    fn open(root: &Path) -> io::Result<Self> {
        let wide: Vec<u16> = root.as_os_str().encode_wide().chain([0]).collect();
        // The buffer is terminated and outlives the call.
        let handle = unsafe { FindFirstChangeNotificationW(wide.as_ptr(), 1, CHANGES) };
        if handle as isize == INVALID {
            return Err(io::Error::last_os_error());
        }
        Ok(Self(handle))
    }

    fn quiet(&self) -> bool {
        // Never re-armed: the first change stays visible to every later check.
        unsafe { WaitForSingleObject(self.0, 0) == TIMEOUT }
    }
}

impl Drop for Watch {
    fn drop(&mut self) {
        unsafe { FindCloseChangeNotification(self.0) };
    }
}

#[derive(Default)]
pub struct Held {
    files: Vec<File>,
    trees: Vec<(Watch, File)>,
    absent: Vec<PathBuf>,
}

fn missing(path: &Path) -> bool {
    matches!(path.symlink_metadata(), Err(error) if error.kind() == io::ErrorKind::NotFound)
}

impl Held {
    pub fn add(&mut self, kind: &str, path: &Path) -> io::Result<()> {
        if !path.is_absolute() {
            return Err(io::Error::other("expected an absolute held input"));
        }
        match kind {
            "file" => {
                let file = OpenOptions::new()
                    .read(true)
                    .share_mode(SHARE_READ)
                    .custom_flags(OPEN_REPARSE_POINT)
                    .open(path)?;
                if !file.metadata()?.is_file() {
                    return Err(io::Error::other("expected an ordinary held file"));
                }
                self.files.push(file);
            }
            "tree" => {
                // Without delete sharing the root cannot be renamed away from its watch.
                let root = OpenOptions::new()
                    .read(true)
                    .share_mode(SHARE_READ | SHARE_WRITE)
                    .custom_flags(BACKUP_SEMANTICS | OPEN_REPARSE_POINT)
                    .open(path)?;
                if !root.metadata()?.is_dir() {
                    return Err(io::Error::other("expected an ordinary held folder"));
                }
                self.trees.push((Watch::open(path)?, root));
            }
            "absent" => {
                if !missing(path) {
                    return Err(io::Error::other("expected an absent input"));
                }
                self.absent.push(path.to_owned());
            }
            _ => return Err(io::Error::other("unknown held input kind")),
        }
        Ok(())
    }

    pub fn unchanged(&self) -> bool {
        self.trees.iter().all(|(watch, _)| watch.quiet()) && self.absent.iter().all(|path| missing(path))
    }

    pub fn count(&self) -> usize {
        self.files.len() + self.trees.len() + self.absent.len()
    }
}

/// Answers until the launcher closes its pipe, the launcher ends, or the hold
/// outlives its limit. Returning releases every handle. `Ok(false)` is a refusal
/// or a change, never a reason to continue.
pub fn serve(
    lines: Receiver<io::Result<String>>,
    output: &mut impl Write,
    launcher_alive: impl Fn() -> bool,
    life: Duration,
) -> io::Result<bool> {
    let end = Instant::now() + life;
    let mut held = Held::default();
    loop {
        if !launcher_alive() || Instant::now() >= end {
            return Ok(false);
        }
        let line = match lines.recv_timeout(Duration::from_millis(100)) {
            Ok(line) => line?,
            Err(RecvTimeoutError::Timeout) => continue,
            Err(RecvTimeoutError::Disconnected) => return Ok(true),
        };
        let (kind, value) = line.split_once(' ').ok_or_else(|| io::Error::other("invalid holder line"))?;
        if kind == "check" {
            let same = held.unchanged();
            let verdict = if same { "same" } else { "changed" };
            writeln!(output, "{verdict} {value} {}", held.count())?;
            output.flush()?;
            if !same {
                return Ok(false);
            }
        } else if held.add(kind, Path::new(value)).is_err() {
            writeln!(output, "refused {}", held.count() + 1)?;
            output.flush()?;
            return Ok(false);
        }
    }
}

pub fn run(parent: u32, life: Duration) -> io::Result<bool> {
    // Retain the launcher's handle before it can exit and its ID be reused.
    if !crate::platform::parent_running(parent) {
        return Err(io::Error::other("launcher unavailable"));
    }
    let (send, lines) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        for line in io::stdin().lock().lines() {
            if send.send(line).is_err() {
                return;
            }
        }
    });
    serve(lines, &mut io::stdout().lock(), || crate::platform::parent_running(parent), life)
}
