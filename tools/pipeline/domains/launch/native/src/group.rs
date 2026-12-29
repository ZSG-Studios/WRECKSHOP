//! Shared process tracking for the Unix process-group backends.
use crate::{Census, platform};
use std::collections::BTreeSet;
use std::io;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::thread;
use std::time::{Duration, Instant};

pub struct Tree {
    child: Child,
    seen: BTreeSet<u32>,
    control: Option<PathBuf>,
    stopped: bool,
    sample: Instant,
}

impl Tree {
    pub fn start(argv: &[String], cwd: &Path, dir: &Path, deadline: Instant, control: bool,
                 writers: [io::PipeWriter; 2], parent: u32) -> io::Result<Self> {
        let [out, err] = writers;
        let mut cmd = Command::new(&argv[0]);
        cmd.args(&argv[1..]).current_dir(cwd).stdin(Stdio::null())
            .stdout(out).stderr(err);
        platform::private_group(&mut cmd);
        if crate::cancelled(dir, parent) { return Err(io::Error::other("start cancelled")); }
        if Instant::now() >= deadline { return Err(io::Error::other("start deadline")); }
        let child = cmd.spawn()?;
        drop(cmd); // Command retains the parent copies of the pipe writers after spawn.
        Ok(Self { seen: BTreeSet::from([child.id()]), child,
            control: control.then(|| dir.to_owned()), stopped: false, sample: Instant::now() })
    }

    pub fn pid(&self) -> u32 { self.child.id() }

    pub fn observed_times(&self) -> io::Result<(u64, u64)> {
        Err(io::Error::new(io::ErrorKind::Unsupported,
            "observed process times require a retained Windows child process handle"))
    }

    pub fn is_test_client(_image: &Path, _incompatible: bool) -> bool { false }

    pub const CRASH_CODE: i32 = 0x5753_4352;

    pub fn simulate_crash(&mut self) -> io::Result<()> {
        Err(io::Error::new(io::ErrorKind::Unsupported,
            "simulated crash requires a retained child process handle"))
    }

    fn members(&mut self) -> io::Result<Vec<String>> {
        let rows = platform::members(self.pid())?;
        self.seen.extend(rows.iter().map(|row| row.0));
        Ok(rows.into_iter().map(|row| row.1).collect())
    }

    pub fn poll(&mut self) -> io::Result<Option<i32>> {
        if self.sample.elapsed() >= Duration::from_millis(100) {
            self.members()?;
            self.sample = Instant::now();
        }
        if let Some(status) = self.child.try_wait()? {
            return Ok(Some(platform::code(status)));
        }
        Ok(None)
    }

    pub fn census(&mut self) -> io::Result<Census> {
        let remaining = self.members()?;
        if let Some(dir) = &self.control {
            // The short-lived middle process may exit between OS samples.
            for file in ["middle.pid", "held.pid", "extra.pid"] {
                let path = dir.join(file);
                if path.is_file() {
                    let pid = std::fs::read_to_string(path)?.trim().parse::<u32>()
                        .map_err(|_| io::Error::other("invalid control observation"))?;
                    self.seen.insert(pid);
                }
            }
        }
        // Ordinary process-group snapshots cannot account for an already reaped grandchild.
        // Only the fixed controls supply their own independent creation records.
        Ok(Census { started: self.seen.len(), complete: self.control.is_some(), remaining })
    }

    pub fn stop(&mut self) -> io::Result<Option<usize>> {
        let limit = Instant::now() + Duration::from_secs(10);
        if self.child.try_wait()?.is_none() || platform::group_alive(self.pid())? {
            platform::stop_group(self.pid())?;
        }
        while self.child.try_wait()?.is_none() || !self.members()?.is_empty() {
            if Instant::now() >= limit { return Err(io::Error::other("owned descendants still active")); }
            thread::sleep(Duration::from_millis(15));
        }
        self.stopped = true;
        // Reaping a process group cannot establish its total lifetime count.
        Ok(None)
    }
}

impl Drop for Tree {
    fn drop(&mut self) {
        if !self.stopped {
            if self.child.try_wait().is_ok_and(|exit| exit.is_none()) || platform::group_alive(self.pid()).unwrap_or(false) {
                let _ = platform::stop_group(self.pid());
            }
            let _ = self.child.try_wait();
        }
    }
}
