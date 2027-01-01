//! Process and transport lifecycle for one Stage 1 server worker.
//! The caller owns committed state and decides whether to accept a reply.

#[cfg(windows)]
#[path = "addon-worker/src/job.rs"]
mod job;
#[cfg(windows)]
mod lifetime;

use super::bindings::{
    Record,
    live::{self, Envelope, Frame, Handshake, Load, Session},
};
use std::{
    collections::VecDeque,
    io::{self, Read, Write},
    path::PathBuf,
    process::{Child, Command, ExitStatus, Stdio},
    sync::{
        Arc, Mutex, OnceLock,
        atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering},
        mpsc::{self, Receiver, RecvTimeoutError, SyncSender, TrySendError},
    },
    thread,
    time::{Duration, Instant},
};

pub(crate) const REPLY_BUDGET: Duration = Duration::from_millis(2);

// PRIVATE WS-310 proposal. Explicit Host-local selection; no environment fallback.
#[derive(Clone, Copy, Debug)]
pub(crate) struct DeadlineSelection {
    pub(crate) run: u64,
    pub(crate) session: u64,
    pub(crate) host_pid: u32,
    pub(crate) host_birth: u64,
    pub(crate) first_tick: u64,
    pub(crate) last_tick: u64,
    pub(crate) limit: u64,
}
impl DeadlineSelection {
    /// Shared scalar policy only: no clock, channel, thread, path or writer.
    /// Startup intent has zero PID/birth; channel creation checks native identity separately.
    pub(crate) fn validate_intent(&self) -> io::Result<()> {
        let positive = |value: u64| value > 0 && value <= i64::MAX as u64;
        let width = self.last_tick.checked_sub(self.first_tick).and_then(|n| n.checked_add(1));
        if !positive(self.run) || !positive(self.session) || !positive(self.first_tick)
            || !positive(self.last_tick) || !width.is_some_and(|n| (3..=16).contains(&n))
            || !(1..=512).contains(&self.limit)
        {
            return Err(io::ErrorKind::InvalidInput.into());
        }
        Ok(())
    }
}
#[derive(Clone, Copy, Debug)]
pub(crate) struct DeadlinePoint {
    pub(crate) envelope: Envelope,
    pub(crate) worker_pid: Option<u32>,
    pub(crate) stage: &'static str,
    pub(crate) offset_ns: i128,
    pub(crate) disposition: &'static str,
    pub(crate) observed: Option<Envelope>,
}
pub(crate) struct DeadlineTrace {
    selection: DeadlineSelection,
    events: SyncSender<DeadlinePoint>,
    attempted: AtomicU64,
    bound_incarnation: AtomicU64,
    bound_pid: AtomicU32,
    binding_ready: AtomicBool,
    local_overflow: AtomicU64,
    unmatched: AtomicU64,
    dropped: AtomicU64,
}
impl DeadlineTrace {
    pub(crate) fn channel(selection: DeadlineSelection)
        -> io::Result<(Arc<Self>, Receiver<DeadlinePoint>)>
    {
        selection.validate_intent()?;
        if selection.host_pid==0 || selection.host_birth==0
        { return Err(io::Error::new(io::ErrorKind::InvalidInput,"invalid bounded deadline selection")); }
        let (events,receiver)=mpsc::sync_channel(512);
        Ok((Arc::new(Self {selection,events,attempted:AtomicU64::new(0),dropped:AtomicU64::new(0),bound_incarnation:AtomicU64::new(0),bound_pid:AtomicU32::new(0),binding_ready:AtomicBool::new(false),local_overflow:AtomicU64::new(0),unmatched:AtomicU64::new(0)}),receiver))
    }
    fn bind_incarnation(&self,incarnation:u64,pid:u32){
        if self.bound_incarnation.compare_exchange(0,incarnation,Ordering::Relaxed,Ordering::Relaxed).is_ok(){
            self.bound_pid.store(pid,Ordering::Relaxed);
            self.binding_ready.store(true,Ordering::Release);
        }
    }
    pub(crate) fn binding(&self)->(u64,u32,u64){
        if !self.binding_ready.load(Ordering::Acquire){return (0,0,self.unmatched.load(Ordering::Relaxed));}
        (self.bound_incarnation.load(Ordering::Relaxed),self.bound_pid.load(Ordering::Relaxed),self.unmatched.load(Ordering::Relaxed))
    }
    pub(crate) fn selection(&self)->DeadlineSelection { self.selection }
    pub(crate) fn counts(&self)->(u64,u64,u64) {
        (self.attempted.load(Ordering::Relaxed),self.dropped.load(Ordering::Relaxed),self.local_overflow.load(Ordering::Relaxed))
    }
    fn record(&self,envelope:Envelope,worker_pid:Option<u32>,deadline:Instant,at:Instant,
        stage:&'static str,disposition:&'static str,observed:Option<Envelope>)
    {
        if !(self.selection.first_tick..=self.selection.last_tick).contains(&envelope.tick){return;}
        let ready=self.binding_ready.load(Ordering::Acquire);
        let incarnation=self.bound_incarnation.load(Ordering::Relaxed);
        if !ready || incarnation==0 || envelope.session!=incarnation || envelope.incarnation!=incarnation ||
            worker_pid.is_some_and(|pid|pid!=self.bound_pid.load(Ordering::Relaxed)) {
            self.unmatched.fetch_add(1,Ordering::Relaxed);return;
        }
        let index=self.attempted.fetch_add(1,Ordering::Relaxed);
        if index>=self.selection.limit { self.dropped.fetch_add(1,Ordering::Relaxed); return; }
        let offset_ns=if at>=deadline { at.duration_since(deadline).as_nanos() as i128 }
            else { -(deadline.duration_since(at).as_nanos() as i128) };
        if self.events.try_send(DeadlinePoint {envelope,worker_pid,stage,offset_ns,disposition,observed}).is_err() {
            self.dropped.fetch_add(1,Ordering::Relaxed);
        }
    }
}
fn completion_shape(completion:&Completion)->(&'static str,Envelope) {
    match *completion {
        Completion::Reply {envelope,..}=>("reply",envelope),
        Completion::Expired {envelope,..}=>("expired",envelope),
        Completion::Unavailable {envelope,..}=>("unavailable",envelope),
        Completion::Failed {envelope,..}=>("failed",envelope),
    }
}
impl Signals {
    fn deadline_point(&self,envelope:Envelope,pid:Option<u32>,deadline:Instant,at:Option<Instant>,
        stage:&'static str,disposition:&'static str,observed:Option<Envelope>)
    {
        if let Some(trace)=self.deadline_trace.get() {
            trace.record(envelope,pid,deadline,at.unwrap_or_else(Instant::now),stage,disposition,observed);
        }
    }
}
pub(crate) const SILENCE_TIMEOUT: Duration = Duration::from_millis(500);

const POLL_INTERVAL: Duration = Duration::from_millis(5);
const SHUTDOWN_GRACE: Duration = Duration::from_millis(100);
const EXIT_GRACE: Duration = Duration::from_millis(100);
const EXIT_POLL: Duration = Duration::from_millis(1);
/// The longest a requested stop waits before `shutdown_complete` answers, for a
/// supervisor that uses `SILENCE_TIMEOUT`. In order: one idle poll that accepts a
/// last request, that exchange, the shutdown grace and its last poll, and the
/// wait for the worker's error stream. A lost worker spends its exit grace in
/// place of the shutdown grace. The operating system's own time to start or end
/// a process has no limit here and is not included.
pub(crate) const STOP_BOUND: Duration = SILENCE_TIMEOUT
    .saturating_add(SHUTDOWN_GRACE)
    .saturating_add(EXIT_GRACE)
    .saturating_add(POLL_INTERVAL.saturating_mul(2));
/// The nominal length of one epoch in a `Load`. It must equal `TICK` in
/// `addon-worker/src/guest/clock.rs`.
const EPOCH_TICK: Duration = Duration::from_millis(10);
/// Kept from the start of a worker's standard error, where its first error is.
const STDERR_LIMIT: u64 = 4 * 1024;
const RESTART_WINDOW: Duration = Duration::from_secs(60);
const RESTART_DELAYS: [Duration; 3] = [
    Duration::from_millis(100),
    Duration::from_millis(250),
    Duration::from_millis(500),
];
const TELEMETRY_CAPACITY: usize = 32;
const WORKER_LOG_ENV: &str = "WRECKSHOP_WORKER_LOG";
const HOST_DEADLINE_SELECTION_ENV:&str="WRECKSHOP_PROTOCOL_DEADLINE_SELECTION";

// The Host-only operand must never reach an initial or replacement worker.
// No inherited selector leaves the ordinary Command environment untouched.
fn remove_host_deadline_selection(command:&mut Command)->io::Result<()> {
    if std::env::var_os(HOST_DEADLINE_SELECTION_ENV).is_none(){return Ok(());}
    #[cfg(windows)] {
        use std::os::windows::ffi::OsStrExt;
        #[link(name="kernel32")]
        unsafe extern "system" {
            fn CompareStringOrdinal(a:*const u16,a_len:i32,b:*const u16,b_len:i32,ignore_case:i32)->i32;
        }
        let expected:Vec<u16>=HOST_DEADLINE_SELECTION_ENV.encode_utf16().collect();
        for (name,_) in std::env::vars_os() {
            let actual:Vec<u16>=name.encode_wide().collect();
            let length=i32::try_from(actual.len()).map_err(|_|io::Error::new(io::ErrorKind::InvalidData,"oversized inherited environment key"))?;
            let compared=unsafe {CompareStringOrdinal(actual.as_ptr(),length,expected.as_ptr(),expected.len() as i32,1)};
            if compared==0 {return Err(io::Error::last_os_error());}
            if compared==2 {command.env_remove(name);}
        }
    }
    // Also suppress the canonical spelling at spawn; on Unix it is the exact key.
    command.env_remove(HOST_DEADLINE_SELECTION_ENV);
    Ok(())
}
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
        load_instance: u64,
        loaded_digest: [u8; 32],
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
    worker_pid: u32,
    deadline: Instant,
}

struct Pending {
    request: Request,
    reported_expiry: bool,
}

#[derive(Default)]
struct Signals {
    deadline_trace: OnceLock<Arc<DeadlineTrace>>,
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
#[derive(Clone,Copy)]
struct DeferredDeadlinePoint {
    envelope:Envelope,pid:Option<u32>,deadline:Instant,at:Instant,
    stage:&'static str,disposition:&'static str,observed:Option<Envelope>,raw_completion:Option<Completion>,
}
pub(crate) struct Supervisor {
    deadline_points:[Option<DeferredDeadlinePoint>;8],
    deadline_overflow:u64,
    requests: SyncSender<Request>,
    completions: Mutex<Receiver<Completion>>,
    telemetry: Mutex<Receiver<Telemetry>>,
    #[cfg(debug_assertions)]
    qualification: Mutex<Receiver<QualificationObservation>>,
    signals: Arc<Signals>,
    pending: Option<Pending>,
}

impl Supervisor {
    fn defer_deadline_point(&mut self,envelope:Envelope,pid:Option<u32>,deadline:Instant,at:Option<Instant>,
        stage:&'static str,disposition:&'static str,observed:Option<Envelope>)
    {
        let Some(trace)=self.signals.deadline_trace.get() else {return;};
        if !(trace.selection.first_tick..=trace.selection.last_tick).contains(&envelope.tick){return;}
        let point=DeferredDeadlinePoint {envelope,pid,deadline,at:at.unwrap_or_else(Instant::now),stage,disposition,observed,raw_completion:None};
        let index=if disposition=="old-expired-drain" {5}else{match stage {"submission-gate"=>0,"host-raw-dequeue"=>1,"host-raw-dequeue-observed"=>2,_=>3}};
        if self.deadline_points[index].is_none(){self.deadline_points[index]=Some(point);}
        else {self.deadline_overflow=self.deadline_overflow.saturating_add(1);}
    }
    fn defer_request_point(&mut self,request:Request,stage:&'static str,disposition:&'static str,observed:Option<Envelope>){
        self.defer_deadline_point(request.envelope,Some(request.worker_pid),request.deadline,None,stage,disposition,observed);
    }
    fn defer_completion_point(&mut self,request:Request,at:Option<Instant>,reported:bool,completion:Completion){
        if self.signals.deadline_trace.get().is_none(){return;}
        let point=DeferredDeadlinePoint {envelope:request.envelope,pid:Some(request.worker_pid),deadline:request.deadline,
            at:at.unwrap_or_else(Instant::now),stage:if reported {"host-old-raw-dequeue"}else{"host-raw-dequeue-observed"},
            disposition:"raw",observed:None,raw_completion:Some(completion)};
        let index=if reported {4}else{2};
        if self.deadline_points[index].is_none(){self.deadline_points[index]=Some(point);}
        else {self.deadline_overflow=self.deadline_overflow.saturating_add(1);}
    }
    pub(crate) fn flush_deadline_points(&mut self){
        for point in self.deadline_points.iter_mut().filter_map(Option::take) {
            let (disposition,observed)=if let Some(raw)=point.raw_completion {
                let (shape,envelope)=completion_shape(&raw);(shape,Some(envelope))
            }else{(point.disposition,point.observed)};
            self.signals.deadline_point(point.envelope,point.pid,point.deadline,Some(point.at),point.stage,disposition,observed);
        }
        if let Some(trace)=self.signals.deadline_trace.get(){trace.local_overflow.fetch_add(self.deadline_overflow,Ordering::Relaxed);}
        self.deadline_overflow=0;
    }
    fn try_exchange_ordinary(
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
            worker_pid:identity.pid,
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

    fn poll_reply_ordinary(&mut self) -> Option<Completion> {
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

    pub(crate) fn deadline_capture_selected(&self)->bool{self.signals.deadline_trace.get().is_some()}
    pub(crate) fn select_deadline_trace(&self, trace: Arc<DeadlineTrace>) -> io::Result<()> {
        self.signals.deadline_trace.set(trace).map_err(|_| io::Error::new(
            io::ErrorKind::AlreadyExists, "deadline capture already selected"))
    }

    pub(crate) fn deadline_point(&self, envelope: Envelope, pid: Option<u32>, deadline: Instant,
        at: Option<Instant>, stage: &'static str, disposition: &'static str,
        observed: Option<Envelope>)
    { self.signals.deadline_point(envelope,pid,deadline,at,stage,disposition,observed); }

    pub(crate) fn start(config: Config) -> io::Result<Self> {
        let now = Instant::now();
        if !config.worker.is_absolute()
            || config.module.is_empty()
            || config.module.len() > live::MAX_MODULE_BYTES
            || config.module.len() != config.load.length as usize
            || config.load.fuel == 0
            || config.load.epochs == 0
            || !ends_before_silence(config.load.epochs, config.silence_timeout)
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
            deadline_points:[None;8],
            deadline_overflow:0,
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
        if let Some(trace)=self.signals.deadline_trace.get(){trace.bind_incarnation(incarnation,pid);}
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

    pub(crate) fn try_exchange(&mut self,envelope:Envelope,record:Record,deadline:Instant,mode:ExchangeMode)
        -> Result<WorkerIdentity,SubmitError>
    {
        if !self.deadline_capture_selected(){return self.try_exchange_ordinary(envelope,record,deadline,mode);}
        self.try_exchange_with_clock(envelope,record,deadline,mode,Instant::now)
    }

    fn try_exchange_with_clock(
        &mut self,
        envelope: Envelope,
        record: Record,
        deadline: Instant,
        mode: ExchangeMode,
        now: impl FnOnce()->Instant,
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
        let submitted = now();
        if submitted >= deadline {
            self.defer_deadline_point(envelope,Some(identity.pid),deadline,Some(submitted),"submission-gate","expired",None);
            return Err(SubmitError::Expired);
        }

        let request = Request {
            mode,
            envelope,
            record,
            submitted,
            worker_pid: identity.pid,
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
        self.defer_deadline_point(envelope,Some(identity.pid),deadline,Some(submitted),"submission-gate","accepted",None);
        Ok(identity)
    }

    pub(crate) fn poll_reply(&mut self) -> Option<Completion> {
        if !self.deadline_capture_selected(){return self.poll_reply_ordinary();}
        self.poll_reply_with_clock(Instant::now)
    }
    fn poll_reply_with_clock(&mut self,now:impl Fn()->Instant)->Option<Completion> {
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
                    self.defer_completion_point(request,None,true,completion);
                    self.defer_request_point(request,"host-poll-classification","old-expired-drain",None);
                    None
                } else {
                    let classified_at=now();
                    let expired=classified_at>=request.deadline;
                    let answer=if expired {Some(request.expired_at(now()))} else {Some(completion)};
                    // Raw shape is extracted only after the final Host sample.
                    self.defer_completion_point(request,Some(classified_at),false,completion);
                    self.defer_deadline_point(request.envelope,Some(request.worker_pid),request.deadline,
                        Some(classified_at),"host-poll-classification",if expired {"expired"} else {"forward-raw"},None);
                    answer
                }
            }
            Err(mpsc::TryRecvError::Disconnected) => {
                let reported = pending.reported_expiry;
                self.pending = None;
                if reported {
                    None
                } else if now() >= request.deadline {
                    Some(request.expired_at(now()))
                } else {
                    Some(request.unavailable())
                }
            }
            Err(mpsc::TryRecvError::Empty)
                if !pending.reported_expiry && now() >= request.deadline =>
            {
                pending.reported_expiry = true;
                let answer=request.expired_at(now());
                self.defer_request_point(request,"host-poll-classification","empty-expired",None);
                Some(answer)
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
        Completion::Expired {envelope:self.envelope,elapsed:self.submitted.elapsed()}
    }
    fn expired_at(self,at:Instant)->Completion {
        Completion::Expired {envelope:self.envelope,elapsed:at.duration_since(self.submitted)}
    }
    #[cfg(test)]
    fn finish_validated_reply(self,envelope:Envelope,record:Record,now:impl Fn()->Instant)->Completion {
        self.finish_validated_reply_observed(envelope,record,now).0
    }
    fn finish_validated_reply_observed(self,envelope:Envelope,record:Record,now:impl Fn()->Instant)->(Completion,Instant) {
        let observed=now();
        let completion=if observed>=self.deadline { self.expired_at(now()) }
            else { Completion::Reply {envelope,record,elapsed:now().duration_since(self.submitted)} };
        (completion,observed)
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
                answer_without_worker(signals, requests, completions, None);
                break;
            };
            if !answer_without_worker(signals, requests, completions, Some(now + delay)) {
                break;
            }
            restarts.push_back(Instant::now());
        }
        let Ok(incarnation) =
            NEXT_INCARNATION.fetch_update(Ordering::Relaxed, Ordering::Relaxed, |current| {
                current.checked_add(1)
            })
        else {
            emit(Telemetry::Disabled);
            answer_without_worker(signals, requests, completions, None);
            break;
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
        let spawned = Worker::spawn(config, incarnation, trace.as_deref());
        let (outcome, pid, outcome_at, stopping) = match spawned {
            Ok(mut worker) => {
                let pid = worker.child.id();
                let loaded = worker
                    .load(config, signals, startup_deadline)
                    .map_err(|reason| worker.failed(reason));
                let ended = worker.failed_at.unwrap_or_else(Instant::now);
                let steps = [
                    Some(worker.spawned_at),
                    worker.ready_at,
                    loaded.is_ok().then_some(ended),
                ];
                let line = start_report(incarnation, Some(pid), started, steps, ended);
                // Only a requested stop interrupts a load.
                let cancelled = matches!(
                    loaded,
                    Err(Failure::Transport(io::ErrorKind::Interrupted))
                );
                BootTrace::record(
                    boot_trace,
                    BootPhase::LoadReturned,
                    Some(incarnation),
                    Some(pid),
                    Some(loaded.is_ok()),
                );
                let result = if cancelled {
                    // This worker was never published, so ending it loses nothing.
                    let result = worker.cancel();
                    signals
                        .clean_shutdown
                        .store(result.is_ok(), Ordering::Relaxed);
                    log_line(&line);
                    result
                } else {
                    match loaded {
                        Ok((load_instance, loaded_digest)) if !signals.stopped() => signals
                            .announce(
                                WorkerIdentity { incarnation, pid },
                                startup_deadline,
                                |ready_at| {
                                    emit(Telemetry::Ready {
                                        incarnation,
                                        pid,
                                        load_instance,
                                        loaded_digest,
                                        cold: ready_at.duration_since(started),
                                        recovery: recovery
                                            .take()
                                            .map(|lost| ready_at.duration_since(lost)),
                                    });
                                },
                                || log_line(&line),
                            )
                            .and_then(|()| worker.serve(config, signals, requests, completions)),
                        unpublished => {
                            log_line(&line);
                            unpublished.map(|_| ())
                        }
                    }
                };
                signals.incarnation.store(0, Ordering::SeqCst);
                if result.is_ok() && !cancelled {
                    let result = worker.shutdown();
                    signals
                        .clean_shutdown
                        .store(result.is_ok(), Ordering::Relaxed);
                    emit(Telemetry::Shutdown {
                        identity: WorkerIdentity { incarnation, pid },
                        result,
                    });
                }
                // Capture the outcome before dropping Worker retires the child.
                let at = worker.failed_at.unwrap_or_else(Instant::now);
                (result, Some(pid), at, signals.stopped())
            }
            Err(failure) => {
                let steps = [None; 3];
                log_line(&start_report(
                    incarnation,
                    failure.pid,
                    started,
                    steps,
                    failure.at,
                ));
                // Without a child there is nothing left for a stop to end.
                let stopping = failure.pid.is_some() && signals.stopped();
                (Err(failure.reason), failure.pid, failure.at, stopping)
            }
        };
        match outcome {
            Ok(()) => return,
            Err(reason) => {
                record_attempt_failure(boot_trace, &mut recovery, incarnation, pid, outcome_at);
                emit(Telemetry::Lost {
                    incarnation,
                    pid,
                    reason,
                });
                if stopping {
                    // This worker failed while the stop was waiting for it.
                    return;
                }
            }
        }
    }
    // No child is left. Any earlier loss was reported before the stop.
    signals.clean_shutdown.store(true, Ordering::Relaxed);
}

/// Answers a request that raced the loss of a worker. Ends at `until`, on a
/// requested stop, or once the caller is gone. Returns whether `until` passed.
fn answer_without_worker(
    signals: &Signals,
    requests: &Receiver<Request>,
    completions: &SyncSender<Completion>,
    until: Option<Instant>,
) -> bool {
    while !signals.stopped() && until.is_none_or(|until| Instant::now() < until) {
        match requests.recv_timeout(POLL_INTERVAL) {
            Ok(request) => {
                if signals.deadline_trace.get().is_none(){let _=completions.try_send(request.unavailable());continue;}
                let completion=request.unavailable();
                let formed_at=Instant::now();
                let send_at=Instant::now();
                let sent=completions.try_send(completion);
                let returned_at=Instant::now();
                // Original unavailable elapsed and handoff precede diagnostics.
                signals.deadline_point(request.envelope,Some(request.worker_pid),request.deadline,
                    Some(formed_at),"no-worker-completion-observed","unavailable",Some(request.envelope));
                signals.deadline_point(request.envelope,Some(request.worker_pid),request.deadline,
                    Some(send_at),"completion-send-attempt","unavailable",Some(request.envelope));
                signals.deadline_point(request.envelope,Some(request.worker_pid),request.deadline,
                    Some(returned_at),"completion-send-return",if sent.is_ok() {"sent"} else {"failed"},Some(request.envelope));
            }
            Err(RecvTimeoutError::Disconnected) => return false,
            Err(RecvTimeoutError::Timeout) => {}
        }
    }
    !signals.stopped()
}

fn record_attempt_failure(
    trace: Option<&BootTrace>,
    recovery: &mut Option<Instant>,
    incarnation: u64,
    pid: Option<u32>,
    observed_at: Instant,
) {
    recovery.get_or_insert(observed_at);
    if let Some(trace) = trace {
        trace.mark_at(
            observed_at,
            BootPhase::AttemptFailed,
            Some(incarnation),
            pid,
            Some(false),
        );
    }
}

impl Signals {
    /// Publishes a loaded worker, then calls `report`, which may block on the
    /// Host's error stream. A slow report must not cost a good start its deadline.
    fn announce(
        &self,
        identity: WorkerIdentity,
        deadline: Instant,
        ready: impl FnOnce(Instant),
        report: impl FnOnce(),
    ) -> Result<(), Failure> {
        let ready_at = Instant::now();
        let published = self.publish_ready(identity, ready_at, deadline);
        if published.is_ok() {
            ready(ready_at);
        }
        report();
        published
    }

    fn publish_ready(
        &self,
        identity: WorkerIdentity,
        observed_at: Instant,
        deadline: Instant,
    ) -> Result<(), Failure> {
        if observed_at >= deadline {
            return Err(Failure::StartupTimeout);
        }
        self.pid.store(identity.pid, Ordering::SeqCst);
        self.incarnation.store(identity.incarnation, Ordering::SeqCst);
        Ok(())
    }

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
    failed_at: Option<Instant>,
    deadline_response: Option<(Instant,Envelope)>,
    spawned_at: Instant,
    ready_at: Option<Instant>,
    /// The start of the worker's standard error and the count of later bytes.
    /// It arrives once the worker closes that stream.
    stderr: Receiver<(Vec<u8>, u64)>,
    _confinement: Confinement,
}

struct SpawnFailure {
    reason: Failure,
    pid: Option<u32>,
    at: Instant,
}

impl SpawnFailure {
    fn before_child(error: io::Error, at: Instant) -> Self {
        Self {
            reason: Failure::Launch(error.kind()),
            pid: None,
            at,
        }
    }

    fn after_child(
        error: io::Error,
        at: Instant,
        child: &mut Child,
        finish_lifetime: impl FnOnce(&mut Child),
    ) -> Self {
        // Keep the actual child identity and failure time before retirement.
        let failure = Self {
            reason: Failure::Launch(error.kind()),
            pid: Some(child.id()),
            at,
        };
        terminate(child);
        finish_lifetime(child);
        failure
    }
}

impl Worker {
    fn spawn(
        config: &Config,
        incarnation: u64,
        trace: Option<&std::path::Path>,
    ) -> Result<Self, SpawnFailure> {
        let mut command = Command::new(&config.worker);
        remove_host_deadline_selection(&mut command)
            .map_err(|error|SpawnFailure::before_child(error,Instant::now()))?;
        command
            .arg("--live")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        if let Some(path) = trace {
            command.env(WORKER_LOG_ENV, path);
        } else {
            command.env_remove(WORKER_LOG_ENV);
        }
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            command.creation_flags(job::DETACHED_PROCESS);
        }
        let spawned = command.spawn();
        let spawn_returned_at = Instant::now();
        if let Some(trace) = config.boot_trace.as_ref() {
            trace.mark_at(
                spawn_returned_at,
                BootPhase::SpawnReturned,
                Some(incarnation),
                spawned.as_ref().ok().map(Child::id),
                Some(spawned.is_ok()),
            );
        }
        let mut child =
            spawned.map_err(|error| SpawnFailure::before_child(error, spawn_returned_at))?;
        #[cfg(windows)]
        let lifetime = config.trace_file.as_deref().and_then(|base| {
            lifetime::Observation::start(base, incarnation, &child)
        });
        let mut stdin = child.stdin.take().expect("piped worker stdin");
        let mut stdout = child.stdout.take().expect("piped worker stdout");
        let errors = child.stderr.take().expect("piped worker stderr");
        let (captured, stderr) = mpsc::sync_channel(1);
        let (outbound, writes) = mpsc::sync_channel(1);
        let (write_results, written) = mpsc::sync_channel(1);
        let (frames, inbound) = mpsc::sync_channel(1);

        // The worker receives no frame until its confinement holds.
        let confined = thread::Builder::new()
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
            })
            .and_then(|_| {
                thread::Builder::new()
                    .name("wreck-worker-errors".into())
                    .spawn(move || {
                        let _ = captured.send(capture_stderr(errors));
                    })
            })
            .and_then(|_| confine(&mut child));

        let confinement = match confined {
            Ok(confinement) => confinement,
            Err(error) => {
                return Err(SpawnFailure::after_child(
                    error,
                    Instant::now(),
                    &mut child,
                    |child| {
                        #[cfg(windows)]
                        if let Some(observation) = lifetime {
                            observation.finish(child);
                        }
                        #[cfg(not(windows))]
                        let _ = child;
                    },
                ));
            }
        };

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
            failed_at: None,
            deadline_response: None,
            spawned_at: spawn_returned_at,
            ready_at: None,
            stderr,
            _confinement: confinement,
        })
    }

    /// Keeps the first failure instant, then names the child's own exit when
    /// that is what closed the pipe.
    fn failed(&mut self, reason: Failure) -> Failure {
        let observed_at = *self.failed_at.get_or_insert_with(Instant::now);
        confirmed_exit(reason, || self.child.try_wait(), observed_at + EXIT_GRACE)
    }

    /// Ends a worker that was never published. An earlier exit is a failure.
    fn cancel(&mut self) -> Result<(), Failure> {
        if let Some(status) = self.child.try_wait().map_err(transport)? {
            return Err(Failure::Exited(status.code()));
        }
        self.child.kill().map_err(transport)?;
        self.child.wait().map(|_| ()).map_err(transport)
    }

    /// `stop` interrupts the wait. An exchange passes none, so it always
    /// drains to its silence cutoff.
    fn send(
        &mut self,
        frame: Frame,
        deadline: Instant,
        stop: Option<&Signals>,
        timeout: Failure,
    ) -> Result<(), Failure> {
        self.session.host(&frame).map_err(transport)?;
        self.outbound.try_send(frame).map_err(|_| broken_pipe())?;
        receive(&self.written, deadline, stop, timeout)
    }

    fn load(
        &mut self,
        config: &Config,
        signals: &Signals,
        deadline: Instant,
    ) -> Result<(u64, [u8; 32]), Failure> {
        let timeout = Failure::StartupTimeout;
        self.send(Frame::Hello(self.handshake), deadline, Some(signals), timeout)?;
        self.read(deadline, Some(signals), timeout)?;
        self.ready_at = Some(Instant::now());
        BootTrace::record(
            config.boot_trace.as_ref(),
            BootPhase::HandshakeReady,
            Some(self.handshake.incarnation),
            Some(self.child.id()),
            None,
        );
        self.send(Frame::Load(config.load), deadline, Some(signals), timeout)?;
        for bytes in config.module.chunks(live::MAX_CHUNK_BYTES) {
            self.send(
                Frame::Chunk {
                    instance: config.load.instance,
                    bytes: bytes.to_vec(),
                },
                deadline,
                Some(signals),
                timeout,
            )?;
        }
        let frame = receive(&self.inbound, deadline, Some(signals), timeout)?;
        let accepted = accepted_load(&mut self.session, frame)?;
        BootTrace::record(
            config.boot_trace.as_ref(),
            BootPhase::Loaded,
            Some(self.handshake.incarnation),
            Some(self.child.id()),
            None,
        );
        Ok(accepted)
    }

    fn read(
        &mut self,
        deadline: Instant,
        stop: Option<&Signals>,
        timeout: Failure,
    ) -> Result<Frame, Failure> {
        let frame = receive(&self.inbound, deadline, stop, timeout)?;
        validate_worker_frame(&mut self.session, frame)
    }

    fn serve(
        &mut self,
        config: &Config,
        signals: &Signals,
        requests: &Receiver<Request>,
        completions: &SyncSender<Completion>,
    ) -> Result<(), Failure> {
        while !signals.stopped() {
            check_idle_worker(self.inbound.try_recv(), || self.child.try_wait())
                .map_err(|reason| self.failed(reason))?;
            let request = match requests.recv_timeout(POLL_INTERVAL) {
                Ok(request) => request,
                Err(RecvTimeoutError::Timeout) => continue,
                Err(RecvTimeoutError::Disconnected) => return Ok(()),
            };
            let capture=signals.deadline_trace.get().is_some();
            if capture {self.deadline_response=None;}
            let dequeued_at=if capture {Some(Instant::now())}else{None};
            let result = self
                .exchange(request, config, signals)
                .map_err(|reason| self.failed(reason));
            let completion = match result {
                Ok(completion) => completion,
                Err(reason) => Completion::Failed {
                    envelope: request.envelope,
                    elapsed: self
                        .failed_at
                        .unwrap_or_else(Instant::now)
                        .duration_since(request.submitted),
                    reason,
                },
            };
            if !capture {
                if completions.try_send(completion).is_err(){return Err(broken_pipe());}
                result?;
                continue;
            }
            let formed_at=Some(Instant::now());
            let send_at=signals.deadline_trace.get().map(|_|Instant::now());
            let handed_off=completions.try_send(completion);
            let returned_at=Some(Instant::now());
            let (shape,observed)=completion_shape(&completion);
            if let Some(at)=dequeued_at {signals.deadline_point(request.envelope,Some(request.worker_pid),request.deadline,Some(at),"supervisor-dequeue","received",None);}
            if let Some((at,raw))=self.deadline_response.take(){
                signals.deadline_point(request.envelope,Some(request.worker_pid),request.deadline,Some(at),
                    "response-decoded-cutoff-read",if raw==request.envelope {"matched-reply-frame"} else {"mismatched-reply-frame"},Some(raw));
            }
            if let Some(at)=formed_at {signals.deadline_point(request.envelope,Some(request.worker_pid),request.deadline,Some(at),"completion-formed",shape,Some(observed));}
            if let Some(at)=send_at {signals.deadline_point(request.envelope,Some(request.worker_pid),request.deadline,Some(at),"completion-send-attempt",shape,Some(observed));}
            if let Some(at)=returned_at {signals.deadline_point(request.envelope,Some(request.worker_pid),request.deadline,Some(at),"completion-send-return",if handed_off.is_ok() {"sent"} else {"failed"},Some(observed));}
            if handed_off.is_err() {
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
        if signals.deadline_trace.get().is_none(){return self.exchange_ordinary(request,config,signals);}
        #[cfg(not(debug_assertions))]
        let _ = signals;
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
            None,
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
        let frame = self.read(cutoff, None, Failure::Silent)?;
        let Frame::Reply { envelope, record } = frame else {
            return Err(Failure::Transport(io::ErrorKind::InvalidData));
        };
        // Snapshot original semantic classification before any diagnostic enqueue.
        let (completion,observed_at)=request.finish_validated_reply_observed(envelope,record,Instant::now);
        if signals.deadline_trace.get().is_some(){self.deadline_response=Some((observed_at,envelope));}
        Ok(completion)
    }

    fn exchange_ordinary(
        &mut self,
        request: Request,
        config: &Config,
        signals: &Signals,
    ) -> Result<Completion, Failure> {
        #[cfg(not(debug_assertions))]
        let _ = signals;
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
            None,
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
        let frame = self.read(cutoff, None, Failure::Silent)?;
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
        if self.outbound.try_send(Frame::Shutdown).is_err() {
            return Err(self.failed(broken_pipe()));
        }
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
        let incarnation = self.handshake.incarnation;
        let line = match self.stderr.recv_timeout(EXIT_GRACE) {
            Ok((kept, dropped)) => stderr_report(incarnation, self.child.id(), &kept, dropped),
            Err(RecvTimeoutError::Timeout) => {
                Some(format!("worker_stderr_unavailable incarnation={incarnation}"))
            }
            Err(RecvTimeoutError::Disconnected) => None,
        };
        if let Some(line) = line {
            log_line(&line);
        }
    }
}

fn log_line(line: &str) {
    let _ = writeln!(io::stderr().lock(), "{line}");
}

/// Where one start spent its time, for diagnosis only. `steps` holds when the
/// spawn returned, the worker was ready and the module was loaded. Each value
/// counts from the step before it. `total_ns` also covers a step that failed.
fn start_report(
    incarnation: u64,
    pid: Option<u32>,
    started: Instant,
    steps: [Option<Instant>; 3],
    ended: Instant,
) -> String {
    let [spawned, ready, loaded] = steps;
    let between = |from: Option<Instant>, to: Option<Instant>| match (from, to) {
        (Some(from), Some(to)) => to.saturating_duration_since(from).as_nanos().to_string(),
        _ => "unset".to_owned(),
    };
    format!(
        "worker_start incarnation={incarnation} pid={} spawn_ns={} handshake_ns={} load_ns={} total_ns={}",
        pid.map_or_else(|| "unset".to_owned(), |pid| pid.to_string()),
        between(Some(started), spawned),
        between(spawned, ready),
        between(ready, loaded),
        between(Some(started), Some(ended)),
    )
}

/// Windows may stretch each tick to its 15.6 ms timer period, so twice the
/// nominal time must still end before the Host gives up on the worker.
fn ends_before_silence(epochs: u64, silence: Duration) -> bool {
    u32::try_from(epochs)
        .ok()
        .and_then(|epochs| EPOCH_TICK.checked_mul(epochs))
        .and_then(|nominal| nominal.checked_mul(2))
        .is_some_and(|longest| longest < silence)
}

/// Reads to the end, so a full pipe never blocks the worker.
fn capture_stderr(mut input: impl Read) -> (Vec<u8>, u64) {
    let mut kept = Vec::new();
    let _ = input.by_ref().take(STDERR_LIMIT).read_to_end(&mut kept);
    let dropped = io::copy(&mut input, &mut io::sink()).unwrap_or(0);
    (kept, dropped)
}

/// One escaped line, so worker text cannot pass for a line of the Host's own.
fn stderr_report(incarnation: u64, pid: u32, kept: &[u8], dropped: u64) -> Option<String> {
    if kept.is_empty() {
        return None;
    }
    let text = String::from_utf8_lossy(kept);
    let text = text.trim_end();
    Some(format!(
        "worker_stderr incarnation={incarnation} pid={pid} dropped_bytes={dropped} text={text:?}"
    ))
}

#[cfg(windows)]
type Confinement = Option<job::Job>;
#[cfg(not(windows))]
type Confinement = ();

/// Fails if a running worker cannot be confined. A worker that has already
/// exited needs no job, and its load reports that exit.
#[cfg(windows)]
fn confine(child: &mut Child) -> io::Result<Confinement> {
    let error = match job::Job::confine(child, job::WORKER_MEMORY) {
        Ok(job) => return Ok(Some(job)),
        Err(error) => error,
    };
    let until = Instant::now() + EXIT_GRACE;
    while child.try_wait()?.is_none() {
        if Instant::now() >= until {
            return Err(error);
        }
        thread::sleep(EXIT_POLL);
    }
    Ok(None)
}

#[cfg(not(windows))]
fn confine(_: &mut Child) -> io::Result<Confinement> {
    Ok(())
}

fn accepted_load(session: &mut Session, frame: Frame) -> Result<(u64, [u8; 32]), Failure> {
    match validate_worker_frame(session, frame)? {
        Frame::Loaded { instance, digest } => Ok((instance, digest)),
        _ => Err(Failure::Transport(io::ErrorKind::InvalidData)),
    }
}

fn validate_worker_frame(session: &mut Session, frame: Frame) -> Result<Frame, Failure> {
    session.worker(&frame).map_err(transport)?;
    if let Frame::Fault { reason, .. } = frame {
        return Err(Failure::Guest(reason));
    }
    Ok(frame)
}

fn check_idle_worker(
    inbound: Result<io::Result<Frame>, mpsc::TryRecvError>,
    try_wait: impl FnOnce() -> io::Result<Option<ExitStatus>>,
) -> Result<(), Failure> {
    let inbound_failure = match inbound {
        Ok(Ok(_)) => return Err(Failure::Transport(io::ErrorKind::InvalidData)),
        Ok(Err(error)) => Some(transport(error)),
        Err(mpsc::TryRecvError::Disconnected) => Some(broken_pipe()),
        Err(mpsc::TryRecvError::Empty) => None,
    };
    // EOF can arrive before this loop checks the original child handle.
    let status = try_wait();
    if let Ok(Some(status)) = &status {
        return Err(Failure::Exited(status.code()));
    }
    if let Some(reason) = inbound_failure {
        return Err(reason);
    }
    status.map(|_| ()).map_err(transport)
}

/// A crashing worker closes its pipes shortly before its handle reports the
/// exit. Wait up to `until` for that exit. Other failures keep their reason.
fn confirmed_exit(
    reason: Failure,
    mut try_wait: impl FnMut() -> io::Result<Option<ExitStatus>>,
    until: Instant,
) -> Failure {
    if !matches!(
        reason,
        Failure::Transport(io::ErrorKind::UnexpectedEof | io::ErrorKind::BrokenPipe)
    ) {
        return reason;
    }
    loop {
        match try_wait() {
            Ok(Some(status)) => return Failure::Exited(status.code()),
            Ok(None) if Instant::now() < until => thread::sleep(EXIT_POLL),
            _ => return reason,
        }
    }
}

fn receive<T>(
    input: &Receiver<io::Result<T>>,
    deadline: Instant,
    stop: Option<&Signals>,
    timeout: Failure,
) -> Result<T, Failure> {
    while !stop.is_some_and(Signals::stopped) {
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

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::{ChildStdin, ChildStdout};

    const HELD_CHILD: &str = "WRECKSHOP_HELD_CHILD";
    const HELD_ENVELOPE: Envelope = Envelope {
        incarnation: 4,
        instance: 9,
        owner: 7,
        generation: 3,
        request: 1,
        session: 1,
        tick: 1,
    };
    const HELD_RECORD: Record = [48, 2, 7, 3, 1, 7, 0, 0, 0, 0, 0, 0];

    /// The host ends of one worker. The case plays the worker.
    struct Pipes {
        sent: Receiver<Frame>,
        written: SyncSender<io::Result<()>>,
        inbound: SyncSender<io::Result<Frame>>,
    }

    /// Runs `test` again in a child process.
    fn held_command(test: &str) -> Command {
        let (_, module) = module_path!().split_once("::").unwrap();
        let mut command = Command::new(std::env::current_exe().unwrap());
        command
            .args(["--exact", &format!("{module}::{test}"), "--nocapture"])
            .env(HELD_CHILD, "1")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null());
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            command.creation_flags(0x0000_0008); // DETACHED_PROCESS
        }
        command
    }

    /// Runs `test` again as a child. Its `exit_when_told` holds it there.
    fn held_child(test: &str) -> (Child, ChildStdin, ChildStdout) {
        let mut child = held_command(test).spawn().unwrap();
        let stdin = child.stdin.take().unwrap();
        let stdout = child.stdout.take().unwrap();
        (child, stdin, stdout)
    }

    /// Returns at once in the case itself. A held child waits here, then exits
    /// with the byte it reads, or with zero once its input closes.
    fn exit_when_told() {
        use std::io::Read;

        if std::env::var_os(HELD_CHILD).is_some() {
            let mut code = [0];
            let _ = io::stdin().read_exact(&mut code);
            std::process::exit(code[0].into());
        }
    }

    fn held_config() -> Config {
        Config {
            worker: std::env::current_exe().unwrap(),
            trace_file: None,
            boot_trace: None,
            build: [0xB2; 32],
            module: vec![0x31],
            load: Load {
                instance: HELD_ENVELOPE.instance,
                digest: [0xA9; 32],
                length: 1,
                profile: live::Profile::Direct,
                fuel: 10,
                epochs: 1,
            },
            startup_timeout: Duration::from_secs(20),
            silence_timeout: Duration::from_secs(20),
        }
    }

    fn held_request() -> Request {
        let submitted = Instant::now();
        Request {
            mode: ExchangeMode::Normal,
            envelope: HELD_ENVELOPE,
            record: HELD_RECORD,
            submitted,
            worker_pid: 456,
            deadline: submitted + Duration::from_secs(20),
        }
    }

    /// Wraps `child` as a worker whose module has finished loading.
    fn loaded_worker(child: Child) -> (Worker, Pipes) {
        let Config {
            build,
            module,
            load,
            ..
        } = held_config();
        let handshake = Handshake {
            version: live::VERSION,
            build,
            incarnation: HELD_ENVELOPE.incarnation,
        };
        let mut session = Session::new(handshake);
        session.host(&Frame::Hello(handshake)).unwrap();
        session.worker(&Frame::Ready(handshake)).unwrap();
        session.host(&Frame::Load(load)).unwrap();
        let instance = load.instance;
        session
            .host(&Frame::Chunk {
                instance,
                bytes: module,
            })
            .unwrap();
        let digest = load.digest;
        session.worker(&Frame::Loaded { instance, digest }).unwrap();

        let (outbound, sent) = mpsc::sync_channel(1);
        let (write_results, written) = mpsc::sync_channel(1);
        let (frames, inbound) = mpsc::sync_channel(1);
        let worker = Worker {
            child,
            #[cfg(windows)]
            lifetime: None,
            outbound,
            written,
            inbound,
            handshake,
            session,
            failed_at: None,
            deadline_response: None,
            spawned_at: Instant::now(),
            ready_at: None,
            // The sender is gone, so retirement has nothing to wait for.
            stderr: mpsc::sync_channel(1).1,
            _confinement: Confinement::default(),
        };
        let pipes = Pipes {
            sent,
            written: write_results,
            inbound: frames,
        };
        (worker, pipes)
    }

    include!("cases/supervisor/accepted_load_requires_the_original_complete_frame.rs");
    include!("cases/supervisor/readiness_at_or_after_deadline_stays_unpublished.rs");
    include!("cases/supervisor/idle_pipe_eof_reports_only_a_confirmed_child_exit.rs");
    include!("cases/supervisor/a_requested_stop_drains_the_exchange_in_flight.rs");
    include!("cases/supervisor/a_requested_stop_without_a_child_is_clean.rs");
    include!("cases/supervisor/a_crash_during_a_requested_stop_reports_its_exit_code.rs");
    include!("cases/supervisor/a_worker_that_dies_during_load_reports_its_exit_code.rs");
    include!("cases/supervisor/cancelling_an_unpublished_worker_reports_an_earlier_exit.rs");
    include!("cases/supervisor/only_a_closed_pipe_waits_for_the_child_exit.rs");
    include!("cases/supervisor/worker_errors_reach_the_host_log_as_one_line.rs");
    include!("cases/supervisor/a_spawned_worker_is_confined_and_its_errors_are_logged.rs");
    include!("cases/supervisor/every_start_reports_where_its_time_went.rs");
    include!("cases/supervisor/a_slow_start_report_cannot_fail_a_good_start.rs");
    include!("cases/supervisor/a_load_that_outlasts_the_silence_limit_is_refused.rs");
    #[cfg(windows)]
    include!("cases/supervisor/a_confined_worker_is_bounded_and_ends_with_its_job.rs");

    #[cfg(windows)]
    include!("cases/supervisor/lifetime_short_write_never_finishes_the_record.rs");
    include!("cases/supervisor/spawn_failure_without_child_keeps_launch_result.rs");
    include!("cases/supervisor/post_spawn_failure_keeps_child_identity_through_retirement.rs");
    include!("cases/supervisor/request_cutoff_distinguishes_formation_dequeue_and_late_drain.rs");
    include!("cases/supervisor/producer_classification_preserves_distinct_elapsed_sample.rs");
    include!("cases/supervisor/selected_trace_retains_old_raw_reply_and_next_request.rs");
    include!("cases/supervisor/selected_no_worker_uses_actual_unavailable_capture_path.rs");
    include!("cases/supervisor/unselected_expired_submit_keeps_capture_state_absent.rs");
    #[cfg(all(feature = "server", not(feature = "client"), windows, target_arch = "x86_64", debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
    include!("supervisor/worker_launch_environment_fixture.rs");
    #[cfg(all(feature = "server", not(feature = "client"), windows, target_arch = "x86_64", debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
    include!("cases/supervisor/worker_launch_drops_selected_host_operand_on_initial_and_replacement.rs");
    #[cfg(all(feature = "server", not(feature = "client"), windows, target_arch = "x86_64", debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
    include!("cases/supervisor/worker_launch_preserves_ordinary_environment_on_initial_and_replacement.rs");
    #[cfg(all(feature = "server", not(feature = "client"), windows, target_arch = "x86_64", debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
    include!("cases/supervisor/worker_launch_selection_respects_platform_key_casing.rs");
}

#[cfg(test)]
mod deadline_selection_controls {
    use super::*;
    fn intent()->DeadlineSelection {DeadlineSelection {run:101,session:202,host_pid:0,host_birth:0,first_tick:2762,last_tick:2764,limit:32}}
    include!("cases/supervisor/shared_deadline_intent_boundaries.rs");
    include!("cases/supervisor/shared_deadline_intent_identities.rs");
    include!("cases/supervisor/deadline_channel_requires_native_identity.rs");
    include!("cases/supervisor/deadline_channel_retains_selection_without_writer.rs");
}
