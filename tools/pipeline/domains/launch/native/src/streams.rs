//! One reader per child pipe. An observation belongs to one supervisor invocation
//! and child. Only EOF followed by a successful flush, sync and join is closed.
use crate::{new_file, record};
use std::fs::File;
use std::io::{self, PipeReader, PipeWriter, Read, Write};
use std::path::Path;
use std::sync::{Arc, atomic::{AtomicBool, AtomicU64, Ordering}};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

struct Reader {
    name: &'static str,
    worker: Option<JoinHandle<io::Result<()>>>,
    bytes: Arc<AtomicU64>,
    eof: Arc<AtomicBool>,
    state: &'static str,
}

impl Reader {
    fn start(name: &'static str, mut source: PipeReader, mut file: File) -> io::Result<Self> {
        let bytes = Arc::new(AtomicU64::new(0));
        let count = Arc::clone(&bytes);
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
        Ok(Self { name, worker: Some(worker), bytes, eof, state: "open" })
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
        format!(r#"{{"name":"{}","state":"{}","bytes":{}}}"#,
            self.name, state, self.bytes.load(Ordering::Acquire))
    }
}

pub struct Streams {
    readers: [Reader; 2],
    start: Instant,
    published: Option<Instant>,
    sequence: u64,
    capture: String,
}

impl Streams {
    pub fn open(dir: &Path, start: Instant, capture: &str) -> Result<(Self, [PipeWriter; 2]), (io::Error, bool)> {
        let no_readers = |error| (error, true);
        let out = new_file(&dir.join("stdout.log")).map_err(no_readers)?;
        let err = new_file(&dir.join("stderr.log")).map_err(no_readers)?;
        let (stdout, out_writer) = io::pipe().map_err(no_readers)?;
        let (stderr, err_writer) = io::pipe().map_err(no_readers)?;
        let mut first = Reader::start("stdout", stdout, out).map_err(no_readers)?;
        let second = match Reader::start("stderr", stderr, err) {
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
        Ok((Self { readers, start, published: None, sequence: 0, capture: capture.into() },
            [out_writer, err_writer]))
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

    pub fn snapshot(&mut self, pid: u32, final_state: bool) -> String {
        self.sequence += 1;
        format!(concat!(r#"{{"schema":1,"capture":"{}","pid":{},"sequence":{},"elapsed_ms":{},"#,
            r#""final":{},"streams":[{},{}]}}"#),
            self.capture, pid, self.sequence, self.start.elapsed().as_millis(), final_state,
            self.readers[0].json(), self.readers[1].json())
    }

    // Keep one replaceable observation for the active role. The terminal
    // snapshot goes into the immutable terminal record after both joins.
    pub fn publish(&mut self, dir: &Path, pid: u32) -> io::Result<()> {
        if !self.failed() && self.published.is_some_and(|at| at.elapsed() < Duration::from_millis(200)) {
            return Ok(());
        }
        let body = self.snapshot(pid, false);
        if self.published.is_none() {
            record(dir, "streams.json", &body)?;
        } else {
            let pending = dir.join(".streams.pending");
            let mut file = new_file(&pending)?;
            writeln!(file, "{body}")?;
            file.flush()?;
            drop(file);
            let target = dir.join("streams.json");
            let until = Instant::now() + Duration::from_millis(100);
            loop {
                match std::fs::rename(&pending, &target) {
                    Ok(()) => break,
                    Err(e) if e.kind() == io::ErrorKind::PermissionDenied && Instant::now() < until =>
                        thread::sleep(Duration::from_millis(2)),
                    Err(e) => return Err(e),
                }
            }
        }
        self.published = Some(Instant::now());
        Ok(())
    }
}
