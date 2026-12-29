//! Process and transport lifecycle for one Stage 1 server worker.
//! The caller owns committed state and decides whether to accept a reply.

#[cfg(windows)]
mod lifetime;

use super::bindings::{
    Record,
    live::{self, Envelope, Frame, Handshake, Load, Session},
};
use std::{
    collections::VecDeque,
    io,
    path::PathBuf,
    process::{Child, Command, Stdio},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering},
        mpsc::{self, Receiver, RecvTimeoutError, SyncSender, TrySendError},
    },
    thread,
    time::{Duration, Instant},
};

pub(crate) const REPLY_BUDGET: Duration = Duration::from_millis(2);
pub(crate) const SILENCE_TIMEOUT: Duration = Duration::from_millis(500);

const POLL_INTERVAL: Duration = Duration::from_millis(5);
const SHUTDOWN_GRACE: Duration = Duration::from_millis(100);
const RESTART_WINDOW: Duration = Duration::from_secs(60);
const RESTART_DELAYS: [Duration; 3] = [
    Duration::from_millis(100),
    Duration::from_millis(250),
    Duration::from_millis(500),
];
const TELEMETRY_CAPACITY: usize = 32;
const WORKER_LOG_ENV: &str = "WRECKSHOP_WORKER_LOG";
const FIRST_INCARNATION: u64 = 1;
static NEXT_INCARNATION: AtomicU64 = AtomicU64::new(FIRST_INCARNATION);

pub(crate) struct Config {
    pub(crate) worker: PathBuf,
    pub(crate) trace_file: Option<PathBuf>,
    pub(crate) boot_trace: Option<BootTrace>,
    pub(crate) build: [u8; 32],
    pub(crate) module: Vec<u8>,
    pub(crate) load: Load,
    pub(crate) startup_timeout: Duration,
    pub(crate) silence_timeout: Duration,
}

/// Host-local boot observations. The receiver is owned outside the worker
/// so an attempt remains visible even if construction never returns a value.
#[derive(Clone)]
pub(crate) struct BootTrace {
    attempt: u64,
    events: SyncSender<BootSample>,
    drops: Arc<AtomicU64>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum BootPhase {
    Handoff,
    EnqueueResult,
    ExecutorEntered,
    ConstructorEntered,
    ConstructorReturned,
    SupervisorEntered,
    AttemptStarted,
    SpawnReturned,
    HandshakeReady,
    Loaded,
    LoadReturned,
    AttemptFailed,
}

#[derive(Clone, Copy, Debug)]
pub(crate) struct BootSample {
    pub(crate) attempt: u64,
    pub(crate) at: Instant,
    pub(crate) phase: BootPhase,
    pub(crate) incarnation: Option<u64>,
    pub(crate) pid: Option<u32>,
    pub(crate) success: Option<bool>,
}

impl BootTrace {
    pub(crate) fn new(attempt: u64, events: SyncSender<BootSample>, drops: Arc<AtomicU64>) -> Self {
        Self {
            attempt,
            events,
            drops,
        }
    }

    pub(crate) fn mark_at(
        &self,
        at: Instant,
        phase: BootPhase,
        incarnation: Option<u64>,
        pid: Option<u32>,
        success: Option<bool>,
    ) {
        if self
            .events
            .try_send(BootSample {
                attempt: self.attempt,
                at,
                phase,
                incarnation,
                pid,
                success,
            })
            .is_err()
        {
            self.drops.fetch_add(1, Ordering::Relaxed);
        }
    }

    pub(crate) fn record(
        trace: Option<&Self>,
        phase: BootPhase,
        incarnation: Option<u64>,
        pid: Option<u32>,
        success: Option<bool>,
    ) {
        if let Some(trace) = trace {
            trace.mark_at(Instant::now(), phase, incarnation, pid, success);
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum SubmitError {
    Unavailable,
    Busy,
    Expired,
}

#[derive(Clone, Copy, Debug)]
pub(crate) enum Completion {
    Reply {
        envelope: Envelope,
        record: Record,
        elapsed: Duration,
    },
    Expired {
        envelope: Envelope,
        elapsed: Duration,
    },
    Unavailable {
        envelope: Envelope,
        elapsed: Duration,
    },
    Failed {
        envelope: Envelope,
        elapsed: Duration,
        reason: Failure,
    },
}

#[derive(Clone, Copy, Debug)]
pub(crate) enum Failure {
    Launch(io::ErrorKind),
    Transport(io::ErrorKind),
    StartupTimeout,
    ShutdownTimeout,
    Exited(Option<i32>),
    Silent,
    Guest(live::FaultReason),
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct WorkerIdentity {
    pub(crate) incarnation: u64,
    pub(crate) pid: u32,
}

#[derive(Clone, Copy, Debug)]
pub(crate) enum Telemetry {
    Ready {
        incarnation: u64,
        pid: u32,
        cold: Duration,
        recovery: Option<Duration>,
    },
    Lost {
        incarnation: u64,
        pid: Option<u32>,
        reason: Failure,
    },
    Shutdown {
        identity: WorkerIdentity,
        result: Result<(), Failure>,
    },
    Disabled,
}

#[derive(Clone, Copy)]
pub(crate) enum ExchangeMode {
    Normal,
    #[cfg(debug_assertions)]
    OwnedWorkerLoss,
}

#[cfg(debug_assertions)]
#[derive(Clone, Copy, Debug)]
pub(crate) struct QualificationObservation {
    pub(crate) envelope: Envelope,
    pub(crate) identity: WorkerIdentity,
    pub(crate) result: Result<Option<i32>, QualificationRefusal>,
}

#[cfg(debug_assertions)]
#[derive(Clone, Copy, Debug)]
pub(crate) enum QualificationRefusal {
    Expired,
    Stopped,
    AlreadyExited(Option<i32>),
    Transport(Failure),
    Os(io::ErrorKind),
    UnconfirmedExit,
}

#[derive(Clone, Copy)]
struct Request {
    mode: ExchangeMode,
    envelope: Envelope,
    record: Record,
    submitted: Instant,
    deadline: Instant,
}

struct Pending {
    request: Request,
    reported_expiry: bool,
}

#[derive(Default)]
struct Signals {
    incarnation: AtomicU64,
    pid: AtomicU32,
    stopped: AtomicBool,
    finished: AtomicBool,
    clean_shutdown: AtomicBool,
    dropped: AtomicU64,
    #[cfg(debug_assertions)]
    qualification: Option<SyncSender<QualificationObservation>>,
}

/// A single caller submits from Prepare and polls from Decide. A reply is
/// transport-correlated only. Each request carries the caller's committed
/// baseline; the supervisor caches the module, never a guest's state.
pub(crate) struct Supervisor {
    requests: SyncSender<Request>,
    completions: Mutex<Receiver<Completion>>,
    telemetry: Mutex<Receiver<Telemetry>>,
    #[cfg(debug_assertions)]
    qualification: Mutex<Receiver<QualificationObservation>>,
    signals: Arc<Signals>,
    pending: Option<Pending>,
}

impl Supervisor {
    pub(crate) fn start(config: Config) -> io::Result<Self> {
        let now = Instant::now();
        if !config.worker.is_absolute()
            || config.module.is_empty()
            || config.module.len() > live::MAX_MODULE_BYTES
            || config.module.len() != config.load.length as usize
            || [config.startup_timeout, config.silence_timeout]
                .into_iter()
                .any(|duration| duration.is_zero() || now.checked_add(duration).is_none())
        {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "invalid live worker configuration",
            ));
        }

        #[cfg(debug_assertions)]
        let (qualification_events, qualification) = mpsc::sync_channel(TELEMETRY_CAPACITY);
        let signals = Arc::new(Signals {
            #[cfg(debug_assertions)]
            qualification: Some(qualification_events),
            ..Signals::default()
        });
        let (requests, work) = mpsc::sync_channel(1);
        let (completed, completions) = mpsc::sync_channel(1);
        let (report, telemetry) = mpsc::sync_channel(TELEMETRY_CAPACITY);
        let lifecycle = Arc::clone(&signals);
        thread::Builder::new()
            .name("wreck-worker-supervisor".into())
            .spawn(move || {
                BootTrace::record(
                    config.boot_trace.as_ref(),
                    BootPhase::SupervisorEntered,
                    None,
                    None,
                    None,
                );
                supervise(&config, &lifecycle, &work, &completed, &report);
                lifecycle.finished.store(true, Ordering::Release);
            })?;

        Ok(Self {
            requests,
            completions: Mutex::new(completions),
            telemetry: Mutex::new(telemetry),
            #[cfg(debug_assertions)]
            qualification: Mutex::new(qualification),
            signals,
            pending: None,
        })
    }

    pub(crate) fn incarnation(&self) -> Option<u64> {
        self.identity().map(|identity| identity.incarnation)
    }

    pub(crate) fn identity(&self) -> Option<WorkerIdentity> {
        // The controller clears incarnation before reusing the PID slot.
        let incarnation = self.signals.incarnation.load(Ordering::SeqCst);
        let pid = self.signals.pid.load(Ordering::SeqCst);
        if incarnation == 0 || incarnation != self.signals.incarnation.load(Ordering::SeqCst) {
            return None;
        }
        Some(WorkerIdentity { incarnation, pid })
    }

    pub(crate) fn request_shutdown(&self) {
        self.signals.stopped.store(true, Ordering::Release);
    }

    pub(crate) fn shutdown_complete(&self) -> Option<bool> {
        self.signals
            .finished
            .load(Ordering::Acquire)
            .then(|| self.signals.clean_shutdown.load(Ordering::Relaxed))
    }

    pub(crate) fn try_exchange(
        &mut self,
        envelope: Envelope,
        record: Record,
        deadline: Instant,
        mode: ExchangeMode,
    ) -> Result<WorkerIdentity, SubmitError> {
        if self.signals.stopped() {
            return Err(SubmitError::Unavailable);
        }
        if self.pending.is_some() {
            return Err(SubmitError::Busy);
        }
        let identity = self
            .identity()
            .filter(|identity| identity.incarnation == envelope.incarnation)
            .ok_or(SubmitError::Unavailable)?;
        let submitted = Instant::now();
        if submitted >= deadline {
            return Err(SubmitError::Expired);
        }

        let request = Request {
            mode,
            envelope,
            record,
            submitted,
            deadline,
        };
        self.requests
            .try_send(request)
            .map_err(|error| match error {
                TrySendError::Full(_) => SubmitError::Busy,
                TrySendError::Disconnected(_) => SubmitError::Unavailable,
            })?;
        self.pending = Some(Pending {
            request,
            reported_expiry: false,
        });
        Ok(identity)
    }

    pub(crate) fn poll_reply(&mut self) -> Option<Completion> {
        let pending = self.pending.as_mut()?;
        let request = pending.request;
        match self
            .completions
            .get_mut()
            .expect("supervisor owns completion channel")
            .try_recv()
        {
            Ok(completion) => {
                let reported = pending.reported_expiry;
                self.pending = None;
                if reported {
                    None
                } else if Instant::now() >= request.deadline {
                    Some(request.expired())
                } else {
                    Some(completion)
                }
            }
            Err(mpsc::TryRecvError::Disconnected) => {
                let reported = pending.reported_expiry;
                self.pending = None;
                if reported {
                    None
                } else if Instant::now() >= request.deadline {
                    Some(request.expired())
                } else {
                    Some(request.unavailable())
                }
            }
            Err(mpsc::TryRecvError::Empty)
                if !pending.reported_expiry && Instant::now() >= request.deadline =>
            {
                pending.reported_expiry = true;
                Some(request.expired())
            }
            Err(mpsc::TryRecvError::Empty) => None,
        }
    }

    pub(crate) fn poll_telemetry(&mut self) -> Option<Telemetry> {
        self.telemetry
            .get_mut()
            .expect("supervisor owns telemetry channel")
            .try_recv()
            .ok()
    }

    #[cfg(debug_assertions)]
    pub(crate) fn poll_qualification(&mut self) -> Option<QualificationObservation> {
        self.qualification
            .get_mut()
            .expect("supervisor owns qualification channel")
            .try_recv()
            .ok()
    }

    pub(crate) fn dropped_telemetry(&self) -> u64 {
        self.signals.dropped.load(Ordering::Relaxed)
    }
}

impl Drop for Supervisor {
    fn drop(&mut self) {
        self.request_shutdown();
    }
}

impl Request {
    fn expired(self) -> Completion {
        Completion::Expired {
            envelope: self.envelope,
            elapsed: self.submitted.elapsed(),
        }
    }

    fn unavailable(self) -> Completion {
        Completion::Unavailable {
            envelope: self.envelope,
            elapsed: self.submitted.elapsed(),
        }
    }
}

fn supervise(
    config: &Config,
    signals: &Signals,
    requests: &Receiver<Request>,
    completions: &SyncSender<Completion>,
    telemetry: &SyncSender<Telemetry>,
) {
    let emit = |event| {
        if telemetry.try_send(event).is_err() {
            signals.dropped.fetch_add(1, Ordering::Relaxed);
        }
    };
    let mut recovery = None;
    let mut restarts = VecDeque::with_capacity(RESTART_DELAYS.len());

    while !signals.stopped() {
        if recovery.is_some() {
            let now = Instant::now();
            restarts.retain(|start: &Instant| now.duration_since(*start) < RESTART_WINDOW);
            let Some(&delay) = RESTART_DELAYS.get(restarts.len()) else {
                emit(Telemetry::Disabled);
                return;
            };
            let retry_at = now + delay;
            while !signals.stopped() && Instant::now() < retry_at {
                // A send racing the previous incarnation's loss still gets a result.
                match requests.recv_timeout(POLL_INTERVAL) {
                    Ok(request) => {
                        let _ = completions.try_send(request.unavailable());
                    }
                    Err(RecvTimeoutError::Disconnected) => return,
                    Err(RecvTimeoutError::Timeout) => {}
                }
            }
            if signals.stopped() {
                return;
            }
            restarts.push_back(Instant::now());
        }
        let Ok(incarnation) =
            NEXT_INCARNATION.fetch_update(Ordering::Relaxed, Ordering::Relaxed, |current| {
                current.checked_add(1)
            })
        else {
            emit(Telemetry::Disabled);
            return;
        };
        let started = Instant::now();
        let startup_deadline = started + config.startup_timeout;
        let boot_trace = config.boot_trace.as_ref();
        if let Some(trace) = boot_trace {
            trace.mark_at(
                started,
                BootPhase::AttemptStarted,
                Some(incarnation),
                None,
                None,
            );
        }

        let trace = config.trace_file.as_ref().map(|file| {
            if incarnation == FIRST_INCARNATION {
                return file.clone();
            }
            let mut path = file.as_os_str().to_os_string();
            path.push(format!(".incarnation-{incarnation}"));
            PathBuf::from(path)
        });
        let (outcome, pid) = match Worker::spawn(config, incarnation, trace.as_deref()) {
            Ok(mut worker) => {
                let pid = worker.child.id();
                let loaded = worker.load(config, signals, startup_deadline);
                BootTrace::record(
                    boot_trace,
                    BootPhase::LoadReturned,
                    Some(incarnation),
                    Some(pid),
                    Some(loaded.is_ok()),
                );
                let result = loaded.and_then(|()| {
                    if signals.stopped() {
                        return Ok(());
                    }
                    let ready_at = Instant::now();
                    if ready_at >= startup_deadline {
                        return Err(Failure::StartupTimeout);
                    }
                    signals.pid.store(pid, Ordering::SeqCst);
                    signals.incarnation.store(incarnation, Ordering::SeqCst);
                    emit(Telemetry::Ready {
                        incarnation,
                        pid,
                        cold: ready_at.duration_since(started),
                        recovery: recovery.take().map(|lost| ready_at.duration_since(lost)),
                    });
                    worker.serve(config, signals, requests, completions)
                });
                signals.incarnation.store(0, Ordering::SeqCst);
                if result.is_ok() {
                    let result = worker.shutdown();
                    signals
                        .clean_shutdown
                        .store(result.is_ok(), Ordering::Relaxed);
                    emit(Telemetry::Shutdown {
                        identity: WorkerIdentity { incarnation, pid },
                        result,
                    });
                }
                (result, Some(pid))
            }
            Err(reason) => (Err(reason), None),
        };
        match outcome {
            Ok(()) => return,
            Err(reason) => {
                recovery.get_or_insert_with(Instant::now);
                BootTrace::record(
                    boot_trace,
                    BootPhase::AttemptFailed,
                    Some(incarnation),
                    pid,
                    Some(false),
                );
                emit(Telemetry::Lost {
                    incarnation,
                    pid,
                    reason,
                });
            }
        }
    }
}

impl Signals {
    fn stopped(&self) -> bool {
        self.stopped.load(Ordering::Acquire)
    }
}

struct Worker {
    child: Child,
    #[cfg(windows)]
    lifetime: Option<lifetime::Observation>,
    outbound: SyncSender<Frame>,
    written: Receiver<io::Result<()>>,
    inbound: Receiver<io::Result<Frame>>,
    handshake: Handshake,
    session: Session,
}

impl Worker {
    fn spawn(
        config: &Config,
        incarnation: u64,
        trace: Option<&std::path::Path>,
    ) -> Result<Self, Failure> {
        let mut command = Command::new(&config.worker);
        command
            .arg("--live")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null());
        if let Some(path) = trace {
            command.env(WORKER_LOG_ENV, path);
        } else {
            command.env_remove(WORKER_LOG_ENV);
        }
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            const CREATE_NO_WINDOW: u32 = 0x0800_0000;
            command.creation_flags(CREATE_NO_WINDOW);
        }
        let spawned = command.spawn();
        BootTrace::record(
            config.boot_trace.as_ref(),
            BootPhase::SpawnReturned,
            Some(incarnation),
            spawned.as_ref().ok().map(Child::id),
            Some(spawned.is_ok()),
        );
        let mut child = spawned.map_err(|error| Failure::Launch(error.kind()))?;
        #[cfg(windows)]
        let lifetime = config.trace_file.as_deref().and_then(|base| {
            lifetime::Observation::start(base, incarnation, &child)
        });
        let mut stdin = child.stdin.take().expect("piped worker stdin");
        let mut stdout = child.stdout.take().expect("piped worker stdout");
        let (outbound, writes) = mpsc::sync_channel(1);
        let (write_results, written) = mpsc::sync_channel(1);
        let (frames, inbound) = mpsc::sync_channel(1);

        let threads = thread::Builder::new()
            .name("wreck-worker-write".into())
            .spawn(move || {
                while let Ok(frame) = writes.recv() {
                    let result = live::write_frame(&mut stdin, &frame);
                    let failed = result.is_err();
                    if write_results.try_send(result).is_err() || failed {
                        break;
                    }
                }
            })
            .and_then(|_| {
                thread::Builder::new()
                    .name("wreck-worker-read".into())
                    .spawn(move || {
                        loop {
                            let result = live::read_frame(&mut stdout);
                            let failed = result.is_err();
                            if frames.try_send(result).is_err() || failed {
                                break;
                            }
                        }
                    })
            });

        if let Err(error) = threads {
            terminate(&mut child);
            #[cfg(windows)]
            if let Some(observation) = lifetime {
                observation.finish(&mut child);
            }
            return Err(Failure::Launch(error.kind()));
        }

        let handshake = Handshake {
            version: live::VERSION,
            build: config.build,
            incarnation,
        };
        Ok(Self {
            child,
            #[cfg(windows)]
            lifetime,
            outbound,
            written,
            inbound,
            handshake,
            session: Session::new(handshake),
        })
    }

    fn send(
        &mut self,
        frame: Frame,
        deadline: Instant,
        signals: &Signals,
        timeout: Failure,
    ) -> Result<(), Failure> {
        self.session.host(&frame).map_err(transport)?;
        self.outbound.try_send(frame).map_err(|_| broken_pipe())?;
        receive(&self.written, deadline, signals, timeout)
    }

    fn load(
        &mut self,
        config: &Config,
        signals: &Signals,
        deadline: Instant,
    ) -> Result<(), Failure> {
        let timeout = Failure::StartupTimeout;
        self.send(Frame::Hello(self.handshake), deadline, signals, timeout)?;
        self.read(deadline, signals, timeout)?;
        BootTrace::record(
            config.boot_trace.as_ref(),
            BootPhase::HandshakeReady,
            Some(self.handshake.incarnation),
            Some(self.child.id()),
            None,
        );
        self.send(Frame::Load(config.load), deadline, signals, timeout)?;
        for bytes in config.module.chunks(live::MAX_CHUNK_BYTES) {
            self.send(
                Frame::Chunk {
                    instance: config.load.instance,
                    bytes: bytes.to_vec(),
                },
                deadline,
                signals,
                timeout,
            )?;
        }
        self.read(deadline, signals, timeout)?;
        BootTrace::record(
            config.boot_trace.as_ref(),
            BootPhase::Loaded,
            Some(self.handshake.incarnation),
            Some(self.child.id()),
            None,
        );
        Ok(())
    }

    fn read(
        &mut self,
        deadline: Instant,
        signals: &Signals,
        timeout: Failure,
    ) -> Result<Frame, Failure> {
        let frame = receive(&self.inbound, deadline, signals, timeout)?;
        self.session.worker(&frame).map_err(transport)?;
        if let Frame::Fault { reason, .. } = frame {
            return Err(Failure::Guest(reason));
        }
        Ok(frame)
    }

    fn serve(
        &mut self,
        config: &Config,
        signals: &Signals,
        requests: &Receiver<Request>,
        completions: &SyncSender<Completion>,
    ) -> Result<(), Failure> {
        while !signals.stopped() {
            match self.inbound.try_recv() {
                Ok(Ok(_)) => return Err(Failure::Transport(io::ErrorKind::InvalidData)),
                Ok(Err(error)) => return Err(transport(error)),
                Err(mpsc::TryRecvError::Disconnected) => return Err(broken_pipe()),
                Err(mpsc::TryRecvError::Empty) => {}
            }
            if let Some(status) = self.child.try_wait().map_err(transport)? {
                return Err(Failure::Exited(status.code()));
            }
            let request = match requests.recv_timeout(POLL_INTERVAL) {
                Ok(request) => request,
                Err(RecvTimeoutError::Timeout) => continue,
                Err(RecvTimeoutError::Disconnected) => return Ok(()),
            };
            let result = self.exchange(request, config, signals);
            let completion = match result {
                Ok(completion) => completion,
                Err(reason) => Completion::Failed {
                    envelope: request.envelope,
                    elapsed: request.submitted.elapsed(),
                    reason,
                },
            };
            if completions.try_send(completion).is_err() {
                return Err(broken_pipe());
            }
            result?;
        }
        Ok(())
    }

    fn exchange(
        &mut self,
        request: Request,
        config: &Config,
        signals: &Signals,
    ) -> Result<Completion, Failure> {
        if request.envelope.incarnation != self.handshake.incarnation {
            return Ok(request.unavailable());
        }
        if Instant::now() >= request.deadline {
            #[cfg(debug_assertions)]
            if matches!(request.mode, ExchangeMode::OwnedWorkerLoss) {
                self.report_qualification(request, signals, Err(QualificationRefusal::Expired));
            }
            return Ok(request.expired());
        }
        // Keep the physical request in flight until it drains or the process
        // is retired. The simulation deadline expires independently.
        let cutoff = Instant::now() + config.silence_timeout;
        let sent = self.send(
            Frame::Exchange {
                envelope: request.envelope,
                record: request.record,
            },
            cutoff,
            signals,
            Failure::Silent,
        );
        match request.mode {
            ExchangeMode::Normal => {}
            #[cfg(debug_assertions)]
            ExchangeMode::OwnedWorkerLoss => {
                let result = match sent {
                    Ok(()) => self.qualify_loss(request.deadline, cutoff, signals),
                    Err(reason) => Err(QualificationRefusal::Transport(reason)),
                };
                self.report_qualification(request, signals, result);
                match result {
                    Ok(code) | Err(QualificationRefusal::AlreadyExited(code)) => {
                        return Err(Failure::Exited(code));
                    }
                    Err(QualificationRefusal::Os(error)) => return Err(Failure::Transport(error)),
                    Err(QualificationRefusal::UnconfirmedExit) => return Err(Failure::Silent),
                    Err(
                        QualificationRefusal::Expired
                        | QualificationRefusal::Stopped
                        | QualificationRefusal::Transport(_),
                    ) => {}
                }
            }
        }
        sent?;
        let frame = self.read(cutoff, signals, Failure::Silent)?;
        let Frame::Reply { envelope, record } = frame else {
            return Err(Failure::Transport(io::ErrorKind::InvalidData));
        };
        if Instant::now() >= request.deadline {
            return Ok(request.expired());
        }
        Ok(Completion::Reply {
            envelope,
            record,
            elapsed: request.submitted.elapsed(),
        })
    }

    #[cfg(debug_assertions)]
    fn qualify_loss(
        &mut self,
        deadline: Instant,
        cutoff: Instant,
        signals: &Signals,
    ) -> Result<Option<i32>, QualificationRefusal> {
        let os = |error: io::Error| QualificationRefusal::Os(error.kind());
        if let Some(status) = self.child.try_wait().map_err(os)? {
            return Err(QualificationRefusal::AlreadyExited(status.code()));
        }
        if signals.stopped() {
            return Err(QualificationRefusal::Stopped);
        }
        if Instant::now() >= deadline {
            return Err(QualificationRefusal::Expired);
        }
        self.child.kill().map_err(os)?;
        while Instant::now() < cutoff {
            if let Some(status) = self.child.try_wait().map_err(os)? {
                return if status.success() {
                    Err(QualificationRefusal::AlreadyExited(status.code()))
                } else {
                    Ok(status.code())
                };
            }
            if signals.stopped() {
                return Err(QualificationRefusal::Stopped);
            }
            thread::sleep(POLL_INTERVAL.min(cutoff.saturating_duration_since(Instant::now())));
        }
        Err(QualificationRefusal::UnconfirmedExit)
    }

    #[cfg(debug_assertions)]
    fn report_qualification(
        &self,
        request: Request,
        signals: &Signals,
        result: Result<Option<i32>, QualificationRefusal>,
    ) {
        let event = QualificationObservation {
            envelope: request.envelope,
            identity: WorkerIdentity {
                incarnation: self.handshake.incarnation,
                pid: self.child.id(),
            },
            result,
        };
        if let Some(events) = &signals.qualification
            && events.try_send(event).is_err()
        {
            signals.dropped.fetch_add(1, Ordering::Relaxed);
        }
    }

    fn shutdown(&mut self) -> Result<(), Failure> {
        self.session.host(&Frame::Shutdown).map_err(transport)?;
        self.outbound
            .try_send(Frame::Shutdown)
            .map_err(|_| broken_pipe())?;
        let until = Instant::now() + SHUTDOWN_GRACE;
        while Instant::now() < until {
            if let Some(status) = self.child.try_wait().map_err(transport)? {
                return if status.success() {
                    Ok(())
                } else {
                    Err(Failure::Exited(status.code()))
                };
            }
            thread::sleep(POLL_INTERVAL);
        }
        Err(Failure::ShutdownTimeout)
    }
}

impl Drop for Worker {
    fn drop(&mut self) {
        terminate(&mut self.child);
        #[cfg(windows)]
        if let Some(observation) = self.lifetime.take() {
            observation.finish(&mut self.child);
        }
    }
}

fn receive<T>(
    input: &Receiver<io::Result<T>>,
    deadline: Instant,
    signals: &Signals,
    timeout: Failure,
) -> Result<T, Failure> {
    while !signals.stopped() {
        let remaining = deadline.saturating_duration_since(Instant::now());
        if remaining.is_zero() {
            return Err(timeout);
        }
        match input.recv_timeout(remaining.min(POLL_INTERVAL)) {
            Ok(value) if Instant::now() < deadline => return value.map_err(transport),
            Ok(_) => return Err(timeout),
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => return Err(broken_pipe()),
        }
    }
    Err(Failure::Transport(io::ErrorKind::Interrupted))
}

fn transport(error: io::Error) -> Failure {
    Failure::Transport(error.kind())
}

fn broken_pipe() -> Failure {
    Failure::Transport(io::ErrorKind::BrokenPipe)
}

fn terminate(child: &mut Child) {
    if !matches!(child.try_wait(), Ok(Some(_))) {
        let _ = child.kill();
        let _ = child.wait();
    }
}
