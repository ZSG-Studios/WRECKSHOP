//! One reader per child pipe. An observation belongs to one supervisor invocation
//! and child. Only EOF followed by a successful flush, sync and join is closed.
use crate::{new_file, record};
use std::fs::File;
use std::io::{self, PipeReader, PipeWriter, Read, Write};
use std::path::Path;
use std::sync::{Arc, OnceLock, atomic::{AtomicBool, AtomicU64, Ordering}};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

#[cfg(target_os = "windows")]
mod windows;
#[cfg(all(test, target_os = "windows"))]
#[path = "cases/stream_publication.rs"]
mod stream_publication;

struct Reader {
    name: &'static str,
    worker: Option<JoinHandle<io::Result<()>>>,
    bytes: Arc<AtomicU64>,
    first_read: Arc<OnceLock<Duration>>,
    eof: Arc<AtomicBool>,
    state: &'static str,
}

impl Reader {
    fn start(name: &'static str, mut source: PipeReader, mut file: File, mut origin: Option<Instant>) -> io::Result<Self> {
        let bytes = Arc::new(AtomicU64::new(0));
        let count = Arc::clone(&bytes);
        let first_read = Arc::new(OnceLock::new());
        let observed = Arc::clone(&first_read);
        let eof = Arc::new(AtomicBool::new(false));
        let closed = Arc::clone(&eof);
        let worker = thread::Builder::new().name(name.into()).spawn(move || {
            let mut buffer = [0_u8; 32 * 1024];
            loop {
                let n = match source.read(&mut buffer) {
                    Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
                    result => result?,
                };
                if n == 0 { break; }
                // Receiver visibility precedes the log write, which may itself fail.
                if let Some(start) = origin.take() {
                    let _ = observed.set(start.elapsed());
                }
                file.write_all(&buffer[..n])?;
                count.fetch_add(n as u64, Ordering::Release);
            }
            closed.store(true, Ordering::Release);
            file.flush()?;
            file.sync_all()?;
            if file.metadata()?.len() != count.load(Ordering::Acquire) {
                return Err(io::Error::other("incomplete stream log"));
            }
            Ok(())
        })?;
        Ok(Self { name, worker: Some(worker), bytes, first_read, eof, state: "open" })
    }

    fn update(&mut self) {
        if self.worker.as_ref().is_some_and(JoinHandle::is_finished) {
            if let Some(worker) = self.worker.take() {
                self.state = if matches!(worker.join(), Ok(Ok(()))) { "closed" } else { "faulted" };
            }
        }
    }

    fn json(&self) -> String {
        let state = if self.state == "open" && self.eof.load(Ordering::Acquire) { "flushing" } else { self.state };
        let bytes = self.bytes.load(Ordering::Acquire);
        let first = self.first_read.get()
            .map(|at| format!(r#","first_read_ns":{}"#, at.as_nanos())).unwrap_or_default();
        format!(r#"{{"name":"{}","state":"{state}","bytes":{bytes}{first}}}"#, self.name)
    }
}

pub struct Streams {
    readers: [Reader; 2],
    start: Instant,
    native_start: Option<(Duration, Duration)>,
    published: Option<Instant>,
    sequence: u64,
    capture: String,
}

impl Streams {
    pub fn open(dir: &Path, start: Instant, capture: &str, live: bool) -> Result<(Self, [PipeWriter; 2]), (io::Error, bool)> {
        let no_readers = |error| (error, true);
        let out = new_file(&dir.join("stdout.log")).map_err(no_readers)?;
        let err = new_file(&dir.join("stderr.log")).map_err(no_readers)?;
        let (stdout, out_writer) = io::pipe().map_err(no_readers)?;
        let (stderr, err_writer) = io::pipe().map_err(no_readers)?;
        let origin = live.then_some(start);
        let mut first = Reader::start("stdout", stdout, out, origin).map_err(no_readers)?;
        let second = match Reader::start("stderr", stderr, err, origin) {
            Ok(reader) => reader,
            Err(error) => {
                drop((out_writer, err_writer));
                let until = Instant::now() + Duration::from_secs(2);
                while first.worker.is_some() && Instant::now() < until {
                    first.update();
                    if first.worker.is_some() { thread::sleep(Duration::from_millis(10)); }
                }
                return Err((error, first.state == "closed"));
            }
        };
        let readers = [first, second];
        Ok((Self { readers, start, native_start: None, published: None, sequence: 0, capture: capture.into() },
            [out_writer, err_writer]))
    }

    pub fn record_native_start(&mut self, begin: Duration, end: Duration) {
        self.native_start = Some((begin, end));
    }

    pub fn update(&mut self) {
        for reader in &mut self.readers { reader.update(); }
    }

    pub fn failed(&self) -> bool {
        self.readers.iter().any(|r| r.state == "faulted")
    }

    pub fn held(&self) -> bool {
        self.readers.iter().any(|r| !r.eof.load(Ordering::Acquire) && r.worker.is_some())
    }

    pub fn drain(&mut self) -> bool {
        let deadline = Instant::now() + Duration::from_secs(2);
        loop {
            self.update();
            if self.readers.iter().all(|r| r.worker.is_none()) { return !self.failed(); }
            if Instant::now() >= deadline { return false; }
            thread::sleep(Duration::from_millis(10));
        }
    }

    pub fn snapshot(&mut self, pid: Option<u32>, final_state: bool) -> String {
        self.sequence += 1;
        // A failed Tree::start need not return a PID. Its capture is still unique.
        let pid = pid.map(|id| format!(r#","pid":{id}"#)).unwrap_or_default();
        let timing = self.native_start.map(|(begin, end)| format!(
            r#","clock":"supervisor-instant","native_start_begin_ns":{},"native_start_end_ns":{}"#,
            begin.as_nanos(), end.as_nanos())).unwrap_or_default();
        let stdout = self.readers[0].json();
        let stderr = self.readers[1].json();
        format!(concat!(r#"{{"schema":1,"capture":"{}"{},"sequence":{},"elapsed_ms":{}{},"#,
            r#""final":{},"streams":[{},{}]}}"#),
            self.capture, pid, self.sequence, self.start.elapsed().as_millis(), timing, final_state,
            stdout, stderr)
    }

    // Keep one replaceable observation for the active role. The terminal
    // snapshot goes into the immutable terminal record after both joins.
    pub fn publish(&mut self, dir: &Path, pid: u32) -> io::Result<()> {
        if !self.failed() && self.published.is_some_and(|at| at.elapsed() < Duration::from_millis(200)) {
            return Ok(());
        }
        let body = self.snapshot(Some(pid), false);
        if self.published.is_none() {
            record(dir, "streams.json", &body)?;
        } else {
            #[cfg(target_os = "windows")]
            windows::replace_snapshot(dir, &body)?;
            #[cfg(not(target_os = "windows"))]
            replace_snapshot(dir, &body)?;
        }
        self.published = Some(Instant::now());
        Ok(())
    }
}

#[cfg(not(target_os = "windows"))]
fn replace_snapshot(dir: &Path, body: &str) -> io::Result<()> {
    let pending = dir.join(".streams.pending");
    let mut file = new_file(&pending)?;
    writeln!(file, "{body}")?;
    file.flush()?;
    drop(file);
    let target = dir.join("streams.json");
    let until = Instant::now() + Duration::from_millis(100);
    loop {
        match std::fs::rename(&pending, &target) {
            Err(error) if error.kind() == io::ErrorKind::PermissionDenied && Instant::now() < until =>
                thread::sleep(Duration::from_millis(2)),
            result => return result,
        }
    }
}
