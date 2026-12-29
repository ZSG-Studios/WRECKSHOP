//! Fixed qualification file IO, owned by the off-tick issuer. Never a control API.
use std::{
    io::{self, Read, Write},
    path::{Path, PathBuf},
    process::{Child, ExitStatus},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, Ordering},
        mpsc::{self, Receiver, SyncSender, TryRecvError},
    },
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};

const FRAME_LIMIT: usize = 32_768;
const PAYLOAD_LIMIT: usize = 4096;
const OPERATION_LIMIT: u32 = 64;
const FILE_BUDGET: Duration = Duration::from_secs(10);
const STOP_BUDGET: Duration = Duration::from_secs(2);
const BACKEND: &str = include_str!("../../shared/networking/connection/private-files.ps1");
const WORKER: &str = include_str!("../../shared/networking/connection/control-files.ps1");

fn refused() -> io::Error {
    io::Error::other("qualification file helper refused; private state preserved")
}
fn remaining(deadline: Instant) -> io::Result<Duration> {
    deadline
        .checked_duration_since(Instant::now())
        .ok_or_else(refused)
}

// A closed, canonical frame codec, not a general JSON or command interpreter.
fn request(id: u32, index: u32, reply: bool, bytes: &[u8]) -> io::Result<Vec<u8>> {
    if !(1..=OPERATION_LIMIT).contains(&id)
        || !(1..=10).contains(&index)
        || bytes.len() > PAYLOAD_LIMIT
        || (!reply && !bytes.is_empty())
    {
        return Err(refused());
    }
    let operation = if reply { "WriteReply" } else { "ReadRequest" };
    let payload = bytes
        .iter()
        .map(u8::to_string)
        .collect::<Vec<_>>()
        .join(",");
    Ok(format!(
        "{{\"Version\":1,\"Id\":{id},\"Operation\":\"{operation}\",\"Index\":{index},\"Bytes\":[{payload}]}}\n"
    ).into_bytes())
}
fn response(bytes: &[u8], id: u32, ready: bool) -> io::Result<Vec<u8>> {
    if bytes.len() > FRAME_LIMIT {
        return Err(refused());
    }
    let status = if ready { "ready" } else { "ok" };
    let prefix = format!("{{\"Version\":1,\"Id\":{id},\"Status\":\"{status}\",\"Bytes\":[");
    let text = std::str::from_utf8(bytes).map_err(|_| refused())?;
    let payload = text
        .strip_prefix(&prefix)
        .and_then(|p| p.strip_suffix("]}"))
        .ok_or_else(refused)?;
    let mut result = Vec::new();
    if !payload.is_empty() {
        for word in payload.split(',') {
            if result.len() == PAYLOAD_LIMIT
                || word.is_empty()
                || word.len() > 3
                || !word.bytes().all(|b| b.is_ascii_digit())
                || (word.len() > 1 && word.starts_with('0'))
            {
                return Err(refused());
            }
            result.push(word.parse::<u8>().map_err(|_| refused())?);
        }
    }
    if ready && !result.is_empty() {
        return Err(refused());
    }
    Ok(result)
}
fn read_frame(reader: &mut impl Read) -> io::Result<Option<Vec<u8>>> {
    let mut frame = Vec::new();
    let mut byte = [0u8; 1];
    loop {
        match reader.read(&mut byte)? {
            0 if frame.is_empty() => return Ok(None),
            0 => return Err(refused()),
            _ if byte[0] == b'\n' => return Ok(Some(frame)),
            _ if frame.len() == FRAME_LIMIT => return Err(refused()),
            _ => frame.push(byte[0]),
        }
    }
}
fn wait_child(child: &Arc<Mutex<Child>>, abort: bool) -> io::Result<ExitStatus> {
    if abort {
        let mut child = child.lock().map_err(|_| refused())?;
        if child.try_wait()?.is_none() && child.kill().is_err() && child.try_wait()?.is_none() {
            return Err(refused());
        }
    }
    let deadline = Instant::now() + STOP_BUDGET;
    loop {
        if let Some(status) = child.lock().map_err(|_| refused())?.try_wait()? {
            return Ok(status);
        }
        if Instant::now() >= deadline {
            return Err(refused());
        }
        thread::sleep(Duration::from_millis(5));
    }
}
#[derive(Clone)]
pub(super) struct Stop {
    child: Arc<Mutex<Child>>,
    cancelled: Arc<AtomicBool>,
}
impl Stop {
    pub(super) fn abort(&self) -> io::Result<()> {
        self.cancelled.store(true, Ordering::Release);
        wait_child(&self.child, true).map(|_| ())
    }
}
#[derive(Debug)]
struct WriteFrame {
    bytes: Vec<u8>,
    done: SyncSender<io::Result<()>>,
}
fn write_frames(mut input: impl Write, requests: Receiver<WriteFrame>, broken: Arc<AtomicBool>) {
    while let Ok(frame) = requests.recv() {
        let result = input.write_all(&frame.bytes).and_then(|_| input.flush());
        let failed = result.is_err();
        if failed {
            broken.store(true, Ordering::Release);
        }
        let _ = frame.done.try_send(result);
        if failed {
            break;
        }
    }
}
fn read_frames(
    mut output: impl Read,
    replies: SyncSender<io::Result<Vec<u8>>>,
    broken: Arc<AtomicBool>,
) {
    loop {
        match read_frame(&mut output) {
            Ok(None) => return,
            Ok(Some(frame)) => {
                if replies.try_send(Ok(frame)).is_err() {
                    broken.store(true, Ordering::Release);
                    return;
                }
            }
            Err(_) => {
                broken.store(true, Ordering::Release);
                let _ = replies.try_send(Err(refused()));
                return;
            }
        }
    }
}
pub(super) struct ControlFiles {
    directory: PathBuf,
    stop: Stop,
    writes: Option<SyncSender<WriteFrame>>,
    replies: Receiver<io::Result<Vec<u8>>>,
    broken: Arc<AtomicBool>,
    threads: Vec<JoinHandle<()>>,
    next: u32,
    failed: bool,
    closed: bool,
}
impl ControlFiles {
    #[cfg(not(windows))]
    pub(super) fn start(_: &Path) -> io::Result<Self> {
        Err(refused())
    }

    #[cfg(windows)]
    pub(super) fn start(directory: &Path) -> io::Result<Self> {
        use sha2::{Digest, Sha256};
        use std::{
            os::windows::process::CommandExt,
            process::{Command, Stdio},
        };
        if !directory.is_absolute()
            || directory
                .components()
                .any(|p| matches!(p, std::path::Component::ParentDir))
        {
            return Err(refused());
        }
        for (source, expected) in [
            (
                BACKEND,
                "1763E0DFF1F28CEEC191A34A9AE8A3D9C85CDF4B92F2D895B47F95FF752B9B51",
            ),
            (
                WORKER,
                "7FCCC0026B85AB8D79D3DA9B8307D6AB40514C5792B3E0D1A8C3953316A24297",
            ),
        ] {
            let digest = Sha256::digest(source.as_bytes())
                .iter()
                .map(|b| format!("{b:02X}"))
                .collect::<String>();
            if digest != expected {
                return Err(refused());
            }
        }
        let script = format!(
            "$backendSource = @'\n{BACKEND}\n'@\n{WORKER}\nStart-ControlFileWorker -Directory $env:WRECKSHOP_CONTROL_DIRECTORY -Role $env:WRECKSHOP_CONTROL_ROLE -BackendSource $backendSource -InputStream ([Console]::OpenStandardInput()) -OutputStream ([Console]::OpenStandardOutput())"
        );
        let executable = PathBuf::from(std::env::var_os("SystemRoot").ok_or_else(refused)?)
            .join("System32/WindowsPowerShell/v1.0/powershell.exe");
        let child = Command::new(executable)
            .args(["-NoProfile", "-NonInteractive", "-Command", &script])
            .env("WRECKSHOP_CONTROL_DIRECTORY", directory)
            .env("WRECKSHOP_CONTROL_ROLE", "server")
            .creation_flags(0x08000000)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()?;
        let child = Arc::new(Mutex::new(child));
        let (write_tx, write_rx) = mpsc::sync_channel::<WriteFrame>(1);
        let (reply_tx, reply_rx) = mpsc::sync_channel(1);
        let broken = Arc::new(AtomicBool::new(false));
        let mut client = Self {
            directory: directory.to_path_buf(),
            stop: Stop {
                child,
                cancelled: Arc::new(AtomicBool::new(false)),
            },
            writes: Some(write_tx),
            replies: reply_rx,
            broken: broken.clone(),
            threads: Vec::new(),
            next: 1,
            failed: false,
            closed: false,
        };
        // Client exists before any fallible pipe/thread setup, so Drop owns the child.
        let (input, output) = {
            let mut child = client.stop.child.lock().map_err(|_| refused())?;
            (child.stdin.take(), child.stdout.take())
        };
        // Release the child mutex before any error can run the owning Drop.
        let input = input.ok_or_else(refused)?;
        let output = output.ok_or_else(refused)?;
        let writer_broken = broken.clone();
        client.threads.push(
            thread::Builder::new()
                .name("control-file-write".into())
                .spawn(move || {
                    write_frames(input, write_rx, writer_broken);
                })?,
        );
        client.threads.push(
            thread::Builder::new()
                .name("control-file-read".into())
                .spawn(move || {
                    read_frames(output, reply_tx, broken);
                })?,
        );
        let ready = client
            .replies
            .recv_timeout(FILE_BUDGET)
            .map_err(|_| refused())??;
        response(&ready, 0, true)?;
        client.idle()?;
        Ok(client)
    }
    pub(super) fn stop_handle(&self) -> Stop {
        self.stop.clone()
    }
    pub(super) fn bound_to(&self, directory: &Path) -> bool {
        self.directory == directory
    }
    fn idle(&self) -> io::Result<()> {
        if self.closed
            || self.failed
            || self.broken.load(Ordering::Acquire)
            || self.stop.cancelled.load(Ordering::Acquire)
            || self
                .stop
                .child
                .lock()
                .map_err(|_| refused())?
                .try_wait()?
                .is_some()
        {
            return Err(refused());
        }
        match self.replies.try_recv() {
            Err(TryRecvError::Empty) => Ok(()),
            _ => Err(refused()),
        }
    }
    fn exchange(&mut self, index: u32, reply: bool, bytes: &[u8]) -> io::Result<Vec<u8>> {
        let packet = request(self.next, index, reply, bytes)?;
        let result = (|| {
            self.idle()?;
            let id = self.next;
            self.next += 1;
            let deadline = Instant::now() + FILE_BUDGET;
            let (done_tx, done_rx) = mpsc::sync_channel(1);
            self.writes
                .as_ref()
                .ok_or_else(refused)?
                .try_send(WriteFrame {
                    bytes: packet,
                    done: done_tx,
                })
                .map_err(|_| refused())?;
            done_rx
                .recv_timeout(remaining(deadline)?)
                .map_err(|_| refused())??;
            let frame = self
                .replies
                .recv_timeout(remaining(deadline)?)
                .map_err(|_| refused())??;
            let result = response(&frame, id, false)?;
            if self.broken.load(Ordering::Acquire)
                || self.stop.cancelled.load(Ordering::Acquire)
                || (reply && !result.is_empty())
            {
                return Err(refused());
            }
            Ok(result)
        })();
        if result.is_err() {
            self.failed = true;
            let _ = self.close();
        }
        result
    }
    pub(super) fn read_request(&mut self, index: u32) -> io::Result<Vec<u8>> {
        self.exchange(index, false, &[])
    }
    pub(super) fn write_reply(&mut self, index: u32, bytes: &[u8]) -> io::Result<()> {
        self.exchange(index, true, bytes).map(|_| ())
    }
    pub(super) fn close(&mut self) -> io::Result<()> {
        if self.closed {
            return if self.failed { Err(refused()) } else { Ok(()) };
        }
        self.writes.take(); // Writer drops stdin after its one outstanding job.
        let abort = self.failed || self.stop.cancelled.load(Ordering::Acquire);
        let status = match wait_child(&self.stop.child, abort) {
            Ok(status) => status,
            Err(_) => {
                self.failed = true;
                wait_child(&self.stop.child, true)?
            }
        };
        let deadline = Instant::now() + STOP_BUDGET;
        while self.threads.iter().any(|t| !t.is_finished()) {
            if Instant::now() >= deadline {
                self.failed = true;
                return Err(refused());
            }
            thread::sleep(Duration::from_millis(5));
        }
        for thread in self.threads.drain(..) {
            if thread.join().is_err() {
                self.failed = true;
            }
        }
        if !status.success()
            || abort
            || self.broken.load(Ordering::Acquire)
            || self.replies.try_recv().is_ok()
        {
            self.failed = true;
        }
        self.closed = true;
        if self.failed { Err(refused()) } else { Ok(()) }
    }
}
impl Drop for ControlFiles {
    fn drop(&mut self) {
        if !self.closed {
            self.failed = true;
            if self.close().is_err() && !self.closed {
                eprintln!(
                    "owned control file helper completion unresolved; private state preserved"
                );
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn server_file_frames_keep_closed_operations_and_original_limits() {
        assert_eq!(
            request(1, 1, false, &[]).unwrap(),
            b"{\"Version\":1,\"Id\":1,\"Operation\":\"ReadRequest\",\"Index\":1,\"Bytes\":[]}\n"
        );
        assert_eq!(request(2, 10, true, &[0, 255]).unwrap(), b"{\"Version\":1,\"Id\":2,\"Operation\":\"WriteReply\",\"Index\":10,\"Bytes\":[0,255]}\n");
        for (id, index) in [(0, 1), (65, 1), (1, 0), (1, 11)] {
            assert!(request(id, index, false, &[]).is_err());
        }
        assert!(request(1, 1, false, &[1]).is_err());
        assert!(request(1, 1, true, &[0; 4097]).is_err());
    }
    #[test]
    fn server_file_responses_require_exact_ready_id_and_complete_bytes() {
        assert!(
            response(
                b"{\"Version\":1,\"Id\":0,\"Status\":\"ready\",\"Bytes\":[]}",
                0,
                true
            )
            .unwrap()
            .is_empty()
        );
        let good = b"{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[0,65,255]}";
        assert_eq!(response(good, 1, false).unwrap(), [0, 65, 255]);
        assert!(response(good, 2, false).is_err());
        for bad in [
            "{\"Version\":1,\"Id\":1,\"Status\":\"refused\",\"Bytes\":[]}",
            "{\"Version\":1,\"Id\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[]}",
            "{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[256]}",
            "{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[01]}",
            "{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[0,]}",
            "{\"Version\":1,\"Id\":1,\"Status\":\"ok\",\"Bytes\":[],\"Path\":\"x\"}",
        ] {
            assert!(response(bad.as_bytes(), 1, false).is_err());
        }
    }
    #[test]
    fn server_file_streams_reject_partial_oversized_and_invalid_frames() {
        assert_eq!(
            read_frame(&mut &b"one\ntwo\n"[..]).unwrap().unwrap(),
            b"one"
        );
        assert!(read_frame(&mut &b"partial"[..]).is_err());
        assert!(read_frame(&mut &vec![b'a'; FRAME_LIMIT + 1][..]).is_err());
        assert!(read_frame(&mut &b""[..]).unwrap().is_none());
        assert!(response(&[255], 1, false).is_err());
        assert!(remaining(Instant::now() - Duration::from_secs(1)).is_err());
    }
    #[test]
    fn server_file_pipe_write_failure_closes_its_bounded_channel() {
        struct Broken;
        impl Write for Broken {
            fn write(&mut self, _: &[u8]) -> io::Result<usize> {
                Err(refused())
            }
            fn flush(&mut self) -> io::Result<()> {
                Ok(())
            }
        }
        let broken = Arc::new(AtomicBool::new(false));
        let (send, receive) = mpsc::sync_channel(1);
        let (done, result) = mpsc::sync_channel(1);
        send.try_send(WriteFrame {
            bytes: vec![1],
            done,
        })
        .unwrap();
        write_frames(Broken, receive, broken.clone());
        assert!(broken.load(Ordering::Acquire));
        assert!(result.try_recv().unwrap().is_err());
        let (done, _) = mpsc::sync_channel(1);
        assert!(
            send.try_send(WriteFrame {
                bytes: vec![1],
                done
            })
            .is_err()
        );
    }
    #[test]
    fn server_file_ready_and_extra_output_keep_distinct_bounded_frames() {
        let broken = Arc::new(AtomicBool::new(false));
        let (send, receive) = mpsc::sync_channel(1);
        let ready = b"{\"Version\":1,\"Id\":0,\"Status\":\"ready\",\"Bytes\":[]}\n";
        read_frames(&ready[..], send, broken.clone());
        assert!(!broken.load(Ordering::Acquire));
        assert!(
            response(&receive.try_recv().unwrap().unwrap(), 0, true)
                .unwrap()
                .is_empty()
        );
        assert!(matches!(
            receive.try_recv(),
            Err(TryRecvError::Disconnected)
        ));

        let broken = Arc::new(AtomicBool::new(false));
        let (send, receive) = mpsc::sync_channel(1);
        let mut extra = ready.to_vec();
        extra.extend_from_slice(ready);
        read_frames(&extra[..], send, broken.clone());
        assert!(broken.load(Ordering::Acquire));
        assert_eq!(
            receive.try_recv().unwrap().unwrap(),
            &ready[..ready.len() - 1]
        );
        assert!(matches!(
            receive.try_recv(),
            Err(TryRecvError::Disconnected)
        ));
    }
}

#[cfg(all(test, windows))]
#[path = "control_file_lifecycle_tests.rs"]
mod lifecycle_tests;
