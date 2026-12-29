#[cfg(all(windows, debug_assertions))]
pub(crate) fn h11_qpc() -> Option<i64> {
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn QueryPerformanceCounter(value: *mut i64) -> i32;
    }
    let mut value = 0;
    // SAFETY: the output pointer addresses a live, writable LARGE_INTEGER.
    let ok = unsafe { QueryPerformanceCounter(&mut value) };
    (ok != 0 && value > 0).then_some(value)
}

#[cfg(all(windows, debug_assertions))]
pub(crate) fn windows_qpc_frequency() -> Option<i64> {
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn QueryPerformanceFrequency(value: *mut i64) -> i32;
    }
    let mut value = 0;
    // SAFETY: the output pointer addresses a live, writable LARGE_INTEGER.
    let ok = unsafe { QueryPerformanceFrequency(&mut value) };
    (ok != 0 && value > 0).then_some(value)
}

mod wire;

#[cfg(test)]
pub(crate) mod tests;

use std::fs::OpenOptions;
use std::io::{self, BufWriter, Write};
use std::path::Path;
use std::sync::mpsc::{self, Receiver, SyncSender, TrySendError};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use bevy::prelude::Resource;

const QUEUE_CAPACITY: usize = 4096;
const MAX_WRITTEN_SAMPLES: u64 = 1_048_576;

#[derive(Clone, Copy)]
pub enum Role {
    Authority,
    Client,
}

#[derive(Clone, Copy)]
pub struct CaptureIdentity {
    pub run_id: u64,
    pub session_id: u64,
    pub process: u64,
    pub role: Role,
}

pub enum Unavailable {
    NotSampled,
    Unsupported,
    NotApplicable,
    Pending,
    Disabled,
}

pub enum Metric<T> {
    Measured(T),
    Unavailable(Unavailable),
}

pub struct Tick {
    pub tick: u64,
    /// Cumulative work owed by the authority when this observation was taken.
    pub scheduled: u64,
    pub completed: u64,
    pub debt: u64,
    /// Elapsed critical path including required waits and excluding pacing.
    pub critical_work: Metric<Duration>,
}

pub struct Frame {
    pub frame: u64,
    pub epoch: Option<u64>,
    pub confirmed_tick: Option<u64>,
    pub app_interval: Metric<Duration>,
    pub cpu_time: Metric<Duration>,
    /// Local time since the recorder origin, sampled with Recorder::elapsed.
    pub input_sample: Metric<Duration>,
    pub render_extent: Metric<[u32; 2]>,
    pub output_extent: Metric<[u32; 2]>,
    pub quality_profile: Metric<u32>,
    pub present_interval: Metric<Duration>,
    pub gpu_time: Metric<Duration>,
    pub display_millihz: Metric<u32>,
    pub input_to_visible: Metric<Duration>,
}

pub enum LinkPhase {
    Input,
    HostInput,
    WorkerReply,
    EffectCommitted,
    ClientConfirmed,
}

pub struct Link {
    pub phase: LinkPhase,
    pub epoch: Option<u64>,
    pub input_sequence: Option<u64>,
    pub request_id: Option<u64>,
    pub tick: Option<u64>,
    pub frame: Option<u64>,
}

pub enum Sample {
    D29ScriptLoaded { host_process: u64, sha256: [u8; 32] },
    GamePeerConnected { local_entity: u64, local_id: u64 },
    GamePeerAmbiguous,
    Tick(Tick),
    Frame(Frame),
    Link(Link),
}

#[derive(Debug, PartialEq, Eq)]
pub enum RecordStatus {
    Queued,
    Dropped,
    WriterClosed,
}

struct Record {
    #[cfg(all(windows, debug_assertions))]
    h11_qpc: Option<i64>,
    sequence: u64,
    elapsed: Duration,
    sample: Sample,
}

enum Message {
    Sample(Record),
    End { attempted: u64 },
}

/// One producer per process capture. Only startup and explicit finish do I/O or wait.
#[derive(Resource)]
pub struct Recorder {
    #[cfg(all(windows, debug_assertions))]
    pub(crate) h11_enabled: bool,
    sender: SyncSender<Message>,
    writer: JoinHandle<io::Result<()>>,
    origin: Instant,
    attempted: u64,
    enqueued: u64,
    disconnected: bool,
}

impl Recorder {
    /// Open a new local capture. The caller supplies a path under its run folder.
    pub fn open(path: &Path, identity: CaptureIdentity) -> io::Result<Self> {
        let file = OpenOptions::new().write(true).create_new(true).open(path)?;
        Self::start_writer(BufWriter::new(file), identity)
    }

    fn start_writer(
        output: impl Write + Send + 'static,
        identity: CaptureIdentity,
    ) -> io::Result<Self> {
        let (sender, receiver) = mpsc::sync_channel(QUEUE_CAPACITY);
        let origin = Instant::now();
        let writer = thread::Builder::new()
            .name("wreckshop-diagnostics".into())
            .spawn(move || write_capture(output, identity, receiver))?;
        Ok(Self {
            sender,
            writer,
            origin,
            #[cfg(all(windows, debug_assertions))]
            h11_enabled: false,
            attempted: 0,
            enqueued: 0,
            disconnected: false,
        })
    }

    pub fn elapsed(&self) -> Duration {
        self.origin.elapsed()
    }

    /// Attempt a submission without waiting for the writer or allocating a payload.
    pub fn record(&mut self, sample: Sample) -> RecordStatus {
        self.record_at(sample, self.elapsed())
    }

    fn record_at(&mut self, sample: Sample, elapsed: Duration) -> RecordStatus {
        self.attempted = self.attempted.saturating_add(1);
        if self.disconnected {
            return RecordStatus::WriterClosed;
        }
        if self.enqueued == MAX_WRITTEN_SAMPLES {
            return RecordStatus::Dropped;
        }

        let record = Record {
            #[cfg(all(windows, debug_assertions))]
            h11_qpc: if self.h11_enabled
                && matches!(
                    &sample,
                    Sample::Frame(_)
                        | Sample::Link(Link {
                            phase: LinkPhase::ClientConfirmed,
                            ..
                        })
                ) {
                h11_qpc()
            } else {
                None
            },
            sequence: self.attempted,
            elapsed,
            sample,
        };
        match self.sender.try_send(Message::Sample(record)) {
            Ok(()) => {
                self.enqueued += 1;
                RecordStatus::Queued
            }
            Err(TrySendError::Full(_)) => RecordStatus::Dropped,
            Err(TrySendError::Disconnected(_)) => {
                self.disconnected = true;
                RecordStatus::WriterClosed
            }
        }
    }

    /// Complete and flush a capture outside the game schedules. This can wait on disk.
    /// Dropping without finish leaves an incomplete capture and never joins the writer.
    pub fn finish(self) -> io::Result<()> {
        let end = self.sender.send(Message::End {
            attempted: self.attempted,
        });
        drop(self.sender);
        self.writer
            .join()
            .map_err(|_| io::Error::other("diagnostics writer panicked"))??;
        end.map_err(|_| io::Error::new(io::ErrorKind::BrokenPipe, "diagnostics writer closed"))
    }
}

fn write_capture(
    mut output: impl Write,
    identity: CaptureIdentity,
    receiver: Receiver<Message>,
) -> io::Result<()> {
    wire::header(&mut output, identity)?;
    let mut last_sequence = 0;
    let mut written = 0;
    for message in receiver {
        match message {
            Message::Sample(record) => {
                wire::gap(&mut output, last_sequence, record.sequence - 1)?;
                wire::sample(&mut output, &record)?;
                if matches!(
                    &record.sample,
                    Sample::GamePeerConnected { .. }
                        | Sample::GamePeerAmbiguous
                        | Sample::D29ScriptLoaded { .. }
                ) {
                    output.flush()?;
                }
                last_sequence = record.sequence;
                written += 1;
            }
            Message::End { attempted } => {
                wire::gap(&mut output, last_sequence, attempted)?;
                wire::end(&mut output, attempted, written)?;
                break;
            }
        }
    }
    output.flush()
}
