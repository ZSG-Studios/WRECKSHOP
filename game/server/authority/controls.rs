//! Finite, explicitly enabled local development controls. Never a wire endpoint.
use super::{Authority, SessionPolicy};
use crate::runtime::supervisor::{BootPhase, BootTrace};
use crate::server::live::restoration_diagnostics::{RestorationDiagnostics, RestorationPhase};
use crate::{
    runtime::selection::Module,
    server::{
        live::{
            WorkerLifecycle,
            worker::{Telemetry, Worker, WorkerConfig, WorkerIdentity},
        },
        sessions::SessionState,
        simulation::Tick,
    },
    shared::physics::lane::Lane,
};
use bevy::prelude::*;
use serde::Deserialize;
use std::{
    io,
    path::Path,
    sync::{
        Mutex,
        mpsc::{self, Receiver, SyncSender, TryRecvError},
    },
    time::{Duration, Instant},
};

#[path = "../live/construction.rs"]
mod construction;
mod restoration {
    //! Single-owner restoration state; work and disposal remain off Update.
    use super::construction::{ConstructionExit, ConstructionPoll, ConstructionSlot};
    use std::{
        io,
        sync::{
            Arc,
            atomic::{AtomicBool, AtomicU64, Ordering},
        },
        time::{Duration, Instant},
    };

    #[derive(Default)]
    pub(super) struct TerminalTruth(Option<bool>);
    impl TerminalTruth {
        pub(super) fn get(&self) -> Option<bool> {
            self.0
        }
        pub(super) fn observe(&mut self, value: Option<bool>) -> Option<bool> {
            if self.0.is_none() {
                self.0 = value;
            }
            self.0
        }
    }

    pub(super) trait OwnedValue: Send + 'static {
        fn request_stop(&self);
        fn terminal(&self) -> Option<bool>;
    }
    #[derive(Clone, Copy, PartialEq, Eq)]
    pub(super) struct Binding {
        pub(super) sequence: u32,
        pub(super) before_tick: u64,
        pub(super) started: Instant,
    }
    impl Binding {
        fn current(self, other: Self, tick: u64) -> bool {
            self == other
                && tick < self.before_tick
                && self.started.elapsed() < Duration::from_secs(8)
        }
    }
    #[derive(Clone, Copy, Debug, PartialEq, Eq)]
    pub(super) enum Refusal {
        Expired,
        Changed,
        Failed,
        Stopped,
    }
    impl Refusal {
        pub(super) fn reason(self) -> &'static str {
            match self {
                Self::Expired => "control deadline expired; prior changes may have applied",
                Self::Changed => "addon restoration request changed",
                Self::Failed => "verified addon restoration failed",
                Self::Stopped => "addon restoration was stopped",
            }
        }
    }

    pub(super) struct Restoration<T: OwnedValue> {
        slot: Option<ConstructionSlot<T, io::Error>>,
        exit: ConstructionExit,
        stopped: bool,
        owner: Option<Binding>,
        adopted: bool,
        draining: bool,
        retiring_current: bool,
        retiring: Option<T>,
        failed: Arc<AtomicBool>,
        elapsed_ns: Arc<AtomicU64>,
    }
    impl<T: OwnedValue> Restoration<T> {
        pub(super) fn new() -> io::Result<Self> {
            let slot = ConstructionSlot::new()?;
            let exit = slot.exit_observer();
            Ok(Self {
                slot: Some(slot),
                exit,
                stopped: false,
                owner: None,
                adopted: false,
                draining: false,
                retiring_current: false,
                retiring: None,
                failed: Arc::new(AtomicBool::new(false)),
                elapsed_ns: Arc::new(AtomicU64::new(0)),
            })
        }
        pub(super) fn stopped(&self) -> bool {
            self.stopped
        }
        pub(super) fn adopted(&self) -> bool {
            self.adopted
        }
        pub(super) fn active(&self) -> bool {
            self.owner.is_some()
        }
        pub(super) fn draining(&self) -> bool {
            self.draining
        }
        pub(super) fn has_owned_work(&self) -> bool {
            self.active()
                || self.adopted
                || self.draining
                || self.retiring.is_some()
                || self.retiring_current
        }
        pub(super) fn elapsed_ns(&self) -> Option<u64> {
            let value = self.elapsed_ns.load(Ordering::Acquire);
            (value != 0).then_some(value)
        }
        pub(super) fn start(
            &mut self,
            owner: Binding,
            construct: impl FnOnce() -> io::Result<T> + Send + 'static,
        ) -> io::Result<()> {
            if self.stopped || self.has_owned_work() || self.failed.load(Ordering::Acquire) {
                return Err(io::Error::other("restoration slot unavailable"));
            }
            let failed = Arc::clone(&self.failed);
            let elapsed = Arc::clone(&self.elapsed_ns);
            elapsed.store(0, Ordering::Release);
            self.slot
                .as_mut()
                .ok_or_else(|| io::Error::other("restoration slot stopped"))?
                .start(
                    owner.started + Duration::from_secs(8),
                    move || {
                        let start = Instant::now();
                        let result = construct();
                        elapsed.store(
                            u64::try_from(start.elapsed().as_nanos()).unwrap_or(u64::MAX),
                            Ordering::Release,
                        );
                        result
                    },
                    move |retired| {
                        retired.request_stop();
                        // This is the executor, never Update. Retain the value through actual disposal.
                        loop {
                            if let Some(clean) = retired.terminal() {
                                if !clean {
                                    failed.store(true, Ordering::Release);
                                }
                                break;
                            }
                            std::thread::sleep(Duration::from_millis(5));
                        }
                    },
                )
                .map_err(|_| io::Error::other("restoration job refused"))?;
            self.owner = Some(owner);
            Ok(())
        }
        fn cancel_job(&mut self) {
            if let Some(slot) = self.slot.as_mut() {
                slot.cancel();
            }
            self.owner = None;
            self.draining = true;
        }
        pub(super) fn poll(&mut self, owner: Binding, tick: u64) -> Result<Option<T>, Refusal> {
            if self.stopped {
                return Err(Refusal::Stopped);
            }
            let Some(active) = self.owner else {
                return Err(Refusal::Changed);
            };
            if !active.current(owner, tick) {
                self.cancel_job();
                return Err(if active == owner {
                    Refusal::Expired
                } else {
                    Refusal::Changed
                });
            }
            match self.slot.as_mut().ok_or(Refusal::Stopped)?.poll() {
                ConstructionPoll::Completed(Ok(value)) => {
                    if active.current(owner, tick) && !self.stopped {
                        self.adopted = true;
                        Ok(Some(value))
                    } else {
                        value.request_stop();
                        self.retiring = Some(value);
                        self.cancel_job();
                        Err(Refusal::Expired)
                    }
                }
                ConstructionPoll::Completed(Err(_)) | ConstructionPoll::Idle => {
                    Err(Refusal::Failed)
                }
                ConstructionPoll::Aborted => {
                    self.failed.store(true, Ordering::Release);
                    Err(Refusal::Failed)
                }
                ConstructionPoll::Cancelled(_) => Err(Refusal::Expired),
                ConstructionPoll::Pending | ConstructionPoll::Draining(_) => Ok(None),
            }
        }
        /// Only the real Loaded/Ready, resume and effective-policy path calls this.
        pub(super) fn activated(&mut self) {
            self.adopted = false;
            self.owner = None;
        }
        pub(super) fn cancel(&mut self, current: &T) {
            self.cancel_job();
            if self.adopted {
                current.request_stop();
                self.retiring_current = true;
                self.adopted = false;
            }
        }
        pub(super) fn stop(&mut self, current: &T) {
            self.stopped = true;
            self.cancel(current);
            if let Some(slot) = self.slot.take() {
                self.exit = slot.shutdown();
            }
        }
        pub(super) fn cleanup(&mut self, current: &T) -> Option<bool> {
            let poll = self.slot.as_mut().map(ConstructionSlot::poll);
            let mut terminal = match poll.unwrap_or(ConstructionPoll::Idle) {
                ConstructionPoll::Idle | ConstructionPoll::Cancelled(_) => true,
                ConstructionPoll::Pending | ConstructionPoll::Draining(_) => false,
                ConstructionPoll::Completed(Err(_)) | ConstructionPoll::Aborted => {
                    self.failed.store(true, Ordering::Release);
                    true
                }
                ConstructionPoll::Completed(Ok(value)) => {
                    value.request_stop();
                    self.retiring = Some(value);
                    false
                }
            };
            if self.retiring_current {
                match current.terminal() {
                    Some(clean) => {
                        if !clean {
                            self.failed.store(true, Ordering::Release);
                        }
                        self.retiring_current = false;
                    }
                    None => terminal = false,
                }
            }
            if let Some(value) = &self.retiring {
                match value.terminal() {
                    Some(clean) => {
                        if !clean {
                            self.failed.store(true, Ordering::Release);
                        }
                        self.retiring = None;
                    }
                    None => terminal = false,
                }
            }
            if self.stopped {
                match self.exit.poll() {
                    Some(clean) => {
                        if !clean {
                            self.failed.store(true, Ordering::Release);
                        }
                    }
                    None => terminal = false,
                }
            }
            self.draining = !terminal;
            terminal.then(|| !self.failed.load(Ordering::Acquire))
        }
    }
    pub(super) fn ready_for_activation(
        adopted: bool,
        loaded: bool,
        tick: u64,
        resume_after: u64,
    ) -> bool {
        adopted && loaded && tick >= resume_after
    }

    #[cfg(test)]
    mod tests {
        use super::*;
        use std::sync::{
            atomic::{AtomicUsize, Ordering},
            mpsc,
        };
        #[derive(Clone)]
        struct FakeValue {
            stops: Arc<AtomicUsize>,
            allow: Arc<AtomicBool>,
        }
        impl FakeValue {
            fn new() -> Self {
                Self {
                    stops: Arc::new(AtomicUsize::new(0)),
                    allow: Arc::new(AtomicBool::new(true)),
                }
            }
        }
        impl OwnedValue for FakeValue {
            fn request_stop(&self) {
                self.stops.fetch_add(1, Ordering::SeqCst);
            }
            fn terminal(&self) -> Option<bool> {
                (self.stops.load(Ordering::SeqCst) > 0 && self.allow.load(Ordering::SeqCst))
                    .then_some(true)
            }
        }
        struct Unblock(Arc<AtomicBool>);
        impl Drop for Unblock {
            fn drop(&mut self) {
                self.0.store(true, Ordering::SeqCst);
            }
        }
        fn binding() -> Binding {
            Binding {
                sequence: 2,
                before_tick: 20,
                started: Instant::now(),
            }
        }
        fn until<T>(mut poll: impl FnMut() -> Option<T>) -> T {
            let deadline = Instant::now() + Duration::from_secs(2);
            loop {
                if let Some(value) = poll() {
                    return value;
                }
                assert!(Instant::now() < deadline, "inert observation deadline");
                std::thread::yield_now();
            }
        }
        fn gated(
            slot: &mut Restoration<FakeValue>,
            owner: Binding,
            value: FakeValue,
        ) -> mpsc::SyncSender<()> {
            let (release, gate) = mpsc::sync_channel(1);
            let (entered, observed) = mpsc::sync_channel(1);
            slot.start(owner, move || {
                entered
                    .send(())
                    .map_err(|_| io::Error::other("inert observer closed"))?;
                gate.recv_timeout(Duration::from_secs(2))
                    .map_err(|_| io::Error::other("inert gate expired"))?;
                Ok(value)
            })
            .unwrap();
            observed.recv_timeout(Duration::from_secs(2)).unwrap();
            release
        }
        fn constructed(slot: &mut Restoration<FakeValue>, owner: Binding) -> FakeValue {
            until(|| match slot.poll(owner, 10) {
                Ok(Some(value)) => Some(value),
                Ok(None) => None,
                Err(reason) => panic!("unexpected inert refusal: {reason:?}"),
            })
        }
        fn closed(slot: &mut Restoration<FakeValue>, current: &FakeValue) {
            slot.stop(current);
            assert!(until(|| slot.cleanup(current)));
        }
        #[test]
        fn restoration_pending_returns_without_second_start() {
            let mut slot = Restoration::new().unwrap();
            let owner = binding();
            let current = FakeValue::new();
            let value = FakeValue::new();
            let release = gated(&mut slot, owner, value.clone());
            assert!(matches!(slot.poll(owner, 10), Ok(None)));
            assert!(slot.start(owner, || Ok(FakeValue::new())).is_err());
            slot.stop(&current);
            release.send(()).unwrap();
            assert!(until(|| slot.cleanup(&current)));
            assert_eq!(value.stops.load(Ordering::SeqCst), 1);
            assert_eq!(current.stops.load(Ordering::SeqCst), 0);
        }
        #[test]
        fn restoration_constructed_value_is_not_loaded_or_enabled() {
            let mut slot = Restoration::new().unwrap();
            let owner = binding();
            slot.start(owner, || Ok(FakeValue::new())).unwrap();
            let value = constructed(&mut slot, owner);
            assert!(slot.adopted());
            assert!(!ready_for_activation(true, false, 11, 11));
            assert!(!ready_for_activation(true, true, 10, 11));
            closed(&mut slot, &value);
            assert_eq!(value.stops.load(Ordering::SeqCst), 1);
        }
        #[test]
        fn restoration_timely_ready_retains_exact_owner_and_single_value() {
            let mut slot = Restoration::new().unwrap();
            let owner = binding();
            let value = FakeValue::new();
            let witness = value.clone();
            slot.start(owner, move || Ok(value)).unwrap();
            let value = constructed(&mut slot, owner);
            assert!(Arc::ptr_eq(&value.stops, &witness.stops));
            assert!(ready_for_activation(slot.adopted(), true, 11, 11));
            slot.activated();
            assert!(!slot.active() && !slot.adopted());
            assert!(matches!(slot.poll(owner, 11), Err(Refusal::Changed)));
            // The regular caller now owns the activated value and its ordinary shutdown.
            value.request_stop();
            closed(&mut slot, &value);
            assert_eq!(value.stops.load(Ordering::SeqCst), 1);
        }
        #[test]
        fn restoration_late_result_is_disposed_without_adoption() {
            let mut slot = Restoration::new().unwrap();
            let owner = binding();
            let current = FakeValue::new();
            let value = FakeValue::new();
            let release = gated(&mut slot, owner, value.clone());
            assert!(matches!(slot.poll(owner, 20), Err(Refusal::Expired)));
            assert!(!slot.adopted());
            release.send(()).unwrap();
            closed(&mut slot, &current);
            assert_eq!(value.stops.load(Ordering::SeqCst), 1);
            assert_eq!(current.stops.load(Ordering::SeqCst), 0);
        }
        #[test]
        fn restoration_failure_and_stop_wait_for_actual_disposal_exit() {
            let mut truth = TerminalTruth::default();
            assert_eq!(truth.observe(None), None);
            assert_eq!(truth.observe(Some(false)), Some(false));
            assert_eq!(truth.observe(Some(true)), Some(false));
            assert_eq!(truth.observe(None), Some(false));
            let current = FakeValue::new();
            let owner = binding();
            let mut failed: Restoration<FakeValue> = Restoration::new().unwrap();
            failed
                .start(owner, || {
                    Err(io::Error::other("inert construction failure"))
                })
                .unwrap();
            assert_eq!(
                until(|| match failed.poll(owner, 10) {
                    Err(reason) => Some(reason),
                    Ok(None) => None,
                    Ok(Some(_)) => panic!("unexpected inert value"),
                }),
                Refusal::Failed
            );
            closed(&mut failed, &current);
            let mut slot = Restoration::new().unwrap();
            let value = FakeValue::new();
            value.allow.store(false, Ordering::SeqCst);
            let _unblock = Unblock(value.allow.clone());
            let release = gated(&mut slot, binding(), value.clone());
            slot.stop(&current);
            release.send(()).unwrap();
            until(|| (value.stops.load(Ordering::SeqCst) == 1).then_some(()));
            assert_eq!(slot.cleanup(&current), None);
            assert!(slot.start(binding(), || Ok(FakeValue::new())).is_err());
            assert!(matches!(slot.poll(binding(), 10), Err(Refusal::Stopped)));
            value.allow.store(true, Ordering::SeqCst);
            assert!(until(|| slot.cleanup(&current)));
        }
        #[test]
        fn restoration_expiry_keeps_possible_prior_change_refusal() {
            let mut slot = Restoration::new().unwrap();
            let owner = binding();
            let current = FakeValue::new();
            let value = FakeValue::new();
            let release = gated(&mut slot, owner, value);
            let reason = slot.poll(owner, owner.before_tick).err().unwrap();
            assert_eq!(
                reason.reason(),
                "control deadline expired; prior changes may have applied"
            );
            release.send(()).unwrap();
            closed(&mut slot, &current);
            // Policy/grants live outside this state machine. No rollback API exists here.
        }
    }
}

use restoration::{Binding, Restoration};

impl restoration::OwnedValue for Worker {
    fn request_stop(&self) {
        self.request_shutdown();
    }
    fn terminal(&self) -> Option<bool> {
        self.shutdown_complete()
    }
}

#[derive(Resource, Default)]
struct RestorationStopRecord(restoration::TerminalTruth);

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq)]
pub(in crate::server) enum ControlExercise {
    #[default]
    AddonDenial,
    D29Display,
}
const DISPLAY_IDS: [&str; 8] = [
    "addon-disabled",
    "movement-denied",
    "grants-restored",
    "expired-generation",
    "bad-second-command",
    "bad-worker-reply",
    "worker-interrupted",
    "fresh-worker-control",
];
impl ControlExercise {
    fn ids(self) -> &'static [&'static str] {
        match self {
            Self::AddonDenial => &IDS,
            Self::D29Display => &DISPLAY_IDS,
        }
    }
}
const IDS: [&str; 10] = [
    "addon-disabled",
    "movement-denied",
    "position-hidden",
    "contact-hidden",
    "grants-restored",
    "expired-generation",
    "bad-second-command",
    "bad-worker-reply",
    "worker-interrupted",
    "fresh-worker-control",
];
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
    control: String,
    before_tick: u64,
}

struct Receipt {
    control: String,
    tick: u64,
    evidence_id: String,
    status: &'static str,
    effective_mask: u32,
    worker_incarnation: Option<u64>,
    server_pid: u32,
    run_id: u64,
    session_id: u64,
    process_identity: u64,
    reason: Option<&'static str>,
    scope: &'static str,
}
impl Receipt {
    fn bytes(&self) -> Vec<u8> {
        fn string(text: &str) -> String {
            let mut encoded = String::from("\"");
            for character in text.chars() {
                match character {
                    '"' => encoded.push_str("\\\""),
                    '\\' => encoded.push_str("\\\\"),
                    c if c.is_control() => encoded.push_str(&format!("\\u{:04x}", c as u32)),
                    c => encoded.push(c),
                }
            }
            encoded.push('"');
            encoded
        }
        format!(r#"{{"Control":{},"Tick":{},"EvidenceId":{},"Status":{},"EffectiveMask":{},"WorkerIncarnation":{},"ServerPid":{},"RunId":{},"SessionId":{},"ProcessIdentity":{},"Reason":{},"Scope":{}}}"#,
            string(&self.control),self.tick,string(&self.evidence_id),string(self.status),self.effective_mask,
            self.worker_incarnation.map_or_else(||"null".into(),|value|value.to_string()),self.server_pid,
            self.run_id,self.session_id,self.process_identity,self.reason.map_or_else(||"null".into(),string),string(self.scope)).into_bytes()
    }
}
pub(in crate::server) struct Bridge {
    requests: SyncSender<(u32, Request)>,
    replies: Receiver<(u32, Receipt)>,
    next: u32,
    exercise: ControlExercise,
    waiting: bool,
    files: Option<super::control_files::ControlFiles>,
}
impl Bridge {
    pub(super) fn prepare_files(&mut self, directory: &Path) -> io::Result<()> {
        if self.files.is_some() {
            return Err(io::Error::other("control file owner already initialized"));
        }
        self.files = Some(super::control_files::ControlFiles::start(directory)?);
        Ok(())
    }
    pub(super) fn file_stop(&self) -> Option<super::control_files::Stop> {
        self.files.as_ref().map(|files| files.stop_handle())
    }
    pub(super) fn close_files(&mut self) -> io::Result<()> {
        self.files
            .as_mut()
            .ok_or_else(|| io::Error::other("control file owner missing"))?
            .close()
    }
    pub(super) fn poll(&mut self, directory: &Path) -> io::Result<()> {
        let files = self
            .files
            .as_mut()
            .filter(|files| files.bound_to(directory))
            .ok_or_else(|| io::Error::other("control file directory changed"))?;
        if self.next > self.exercise.ids().len() as u32 {
            return Ok(());
        }
        if self.waiting {
            match self.replies.try_recv() {
                Ok((sequence, receipt)) if sequence == self.next => {
                    let bytes = receipt.bytes();
                    files.write_reply(sequence, &bytes)?;
                    self.next += 1;
                    self.waiting = false;
                }
                Ok(_) | Err(TryRecvError::Disconnected) => {
                    return Err(io::Error::other("control sequence refused"));
                }
                Err(TryRecvError::Empty) => (),
            }
        } else {
            let path = directory.join(format!("control-{}.request", self.next));
            match std::fs::symlink_metadata(&path) {
                Err(error) if error.kind() == io::ErrorKind::NotFound => (),
                Err(error) => return Err(error),
                Ok(_) => {
                    let bytes = files.read_request(self.next)?;
                    let request: Request = toml::from_str(
                        std::str::from_utf8(&bytes)
                            .map_err(|_| io::Error::other("control encoding refused"))?,
                    )
                    .map_err(|_| io::Error::other("control grammar refused"))?;
                    if request.control != self.exercise.ids()[self.next as usize - 1]
                        || request.before_tick == 0
                    {
                        return Err(io::Error::other("control identity refused"));
                    }
                    self.requests
                        .try_send((self.next, request))
                        .map_err(|_| io::Error::other("control queue refused"))?;
                    self.waiting = true;
                }
            }
        }
        Ok(())
    }
}
#[derive(Resource)]
pub(super) struct LocalControls {
    requests: Mutex<Receiver<(u32, Request)>>,
    replies: SyncSender<(u32, Receipt)>,
    module: Module,
    ceiling: SessionPolicy,
    expected_build: Option<[u8; 32]>,
    enabled: bool,
    pending: Option<(u32, Request, Instant)>,
    restoration: Restoration<Worker>,
    adapter_timing: adapter_timing::Attempt,
    identity: [u64; 3],
    probe: Probe,
    probe_until: u64,
    resume_after: u64,
    loss: Option<LossArm>,
}
struct LossArm {
    target: u64,
    expected: WorkerIdentity,
    selected: Option<crate::runtime::bindings::live::Envelope>,
    lost: bool,
    ready: Option<WorkerIdentity>,
}
#[derive(Clone, Copy, Default)]
enum Probe {
    #[default]
    None,
    StaleInput,
    Counters,
    Reply,
}
impl LocalControls {
    #[cfg(debug_assertions)]
    pub(super) fn take_owned_loss(
        &mut self,
        envelope: crate::runtime::bindings::live::Envelope,
        record: crate::runtime::bindings::Record,
    ) -> bool {
        let Some(loss) = self.loss.as_mut() else {
            return false;
        };
        if loss.selected.is_some()
            || envelope.tick != loss.target
            || record[7] == 0
            || envelope.incarnation != loss.expected.incarnation
        {
            return false;
        }
        loss.selected = Some(envelope);
        true
    }
    pub(super) fn input_fixture(
        &self,
        mut input: crate::shared::networking::InputIntent,
        tick: u64,
    ) -> crate::shared::networking::InputIntent {
        if matches!(self.probe, Probe::StaleInput)
            && tick <= self.probe_until
            && matches!(input.action, crate::shared::networking::Action::Move(_))
        {
            input.epoch = input.epoch.wrapping_sub(1);
        }
        input
    }
    pub(super) fn reply_fixture(
        &self,
        mut reply: crate::runtime::bindings::Record,
        tick: u64,
    ) -> Option<(crate::runtime::bindings::Record, &'static str)> {
        if tick > self.probe_until || reply[6] == 0 {
            return None;
        }
        match self.probe {
            Probe::Counters => {
                reply[8] = reply[8].wrapping_add(1);
                Some((reply, "bad-second-command"))
            }
            Probe::Reply => {
                reply[11] = 1;
                Some((reply, "bad-worker-reply"))
            }
            _ => None,
        }
    }
    pub(super) fn enabled(&self) -> bool {
        self.enabled
    }
}
fn copy_module(module: &Module) -> Module {
    Module {
        id: module.id.clone(),
        version: module.version.clone(),
        requested: module.requested.clone(),
        path: module.path.clone(),
        bytes: module.bytes.clone(),
        digest: module.digest,
    }
}
pub(in crate::server) fn install(
    app: &mut App,
    directory: &Path,
    module: &Module,
) -> Result<Option<Bridge>, String> {
    install_for_exercise(app, directory, module, ControlExercise::AddonDenial)
}
// Only the existing original supervised fixture owner may supply this closed case.
// This does not enable qualification, change permissions or accept new wire data.
pub(in crate::server) fn install_for_exercise(
    app: &mut App,
    directory: &Path,
    module: &Module,
    exercise: ControlExercise,
) -> Result<Option<Bridge>, String> {
    if !super::issuer::qualification_enabled(directory)? {
        return Ok(None);
    }
    if !cfg!(debug_assertions) {
        return Err("local qualification requires a debug-assertion build".into());
    }
    fn identity(name: &str) -> Result<u64, String> {
        std::env::var(name)
            .ok()
            .and_then(|value| value.parse().ok())
            .filter(|id| *id != 0)
            .ok_or_else(|| format!("local qualification requires {name}"))
    }
    let ids = [
        identity("WRECKSHOP_LIVE_RUN_ID")?,
        identity("WRECKSHOP_LIVE_SESSION_ID")?,
        identity("WRECKSHOP_LIVE_PROCESS_ID")?,
    ];
    let expected_build = match std::env::var("WRECKSHOP_LIVE_WORKER_SHA256") {
        Ok(text) if text.len() == 64 && text.bytes().all(|byte| byte.is_ascii_hexdigit()) => {
            let mut digest = [0; 32];
            for (index, byte) in digest.iter_mut().enumerate() {
                *byte = u8::from_str_radix(&text[index * 2..index * 2 + 2], 16)
                    .map_err(|_| "invalid worker pin")?;
            }
            Some(digest)
        }
        _ => return Err("local qualification requires the reviewed worker digest".into()),
    };
    let ceiling = *app
        .world()
        .get_resource::<SessionPolicy>()
        .ok_or("missing explicit policy")?;
    let (request_tx, request_rx) = mpsc::sync_channel(1);
    let (reply_tx, reply_rx) = mpsc::sync_channel(1);
    let restoration =
        Restoration::new().map_err(|_| "could not prepare owned addon restoration executor")?;
    app.insert_resource(RestorationStopRecord::default());
    app.insert_resource(LocalControls {
        requests: Mutex::new(request_rx),
        replies: reply_tx,
        module: copy_module(module),
        ceiling,
        expected_build,
        enabled: true,
        pending: None,
        restoration,
        adapter_timing: adapter_timing::Attempt::default(),
        identity: ids,
        probe: Probe::None,
        probe_until: 0,
        resume_after: 0,
        loss: None,
    })
    .add_systems(
        Update,
        (
            drain_restoration,
            drive.run_if(in_state(SessionState::Open)),
        )
            .chain(),
    );
    Ok(Some(Bridge {
        requests: request_tx,
        replies: reply_rx,
        next: 1,
        exercise,
        waiting: false,
        files: None,
    }))
}
fn drive(
    mut local: ResMut<LocalControls>,
    mut authority: ResMut<Authority>,
    mut policy: ResMut<SessionPolicy>,
    mut worker: ResMut<Worker>,
    tick: Res<Tick>,
    mut lane: ResMut<Lane>,
    mut lifecycle: MessageReader<WorkerLifecycle>,
    mut diagnostics: RestorationDiagnostics,
) {
    if local.restoration.stopped() {
        return;
    }
    for WorkerLifecycle(event) in lifecycle.read() {
        if let Some(loss) = local.loss.as_mut() {
            match *event {
                Telemetry::Lost {
                    incarnation, pid, ..
                } if incarnation == loss.expected.incarnation && pid == Some(loss.expected.pid) => {
                    loss.lost = true
                }
                Telemetry::Ready {
                    incarnation, pid, ..
                } if loss.selected.is_some() && incarnation != loss.expected.incarnation => {
                    loss.ready = Some(WorkerIdentity { incarnation, pid })
                }
                _ => (),
            }
        }
    }
    if local.pending.is_none() {
        let request = local
            .requests
            .lock()
            .expect("local control reader")
            .try_recv();
        if let Ok((sequence, request)) = request {
            local.pending = Some((sequence, request, Instant::now()));
        }
    }
    let Some((sequence, request, started)) = local.pending.take() else {
        return;
    };
    let mut pending = false;
    let mut reason = None;
    if tick.current() >= request.before_tick || started.elapsed() >= Duration::from_secs(8) {
        reason = Some("control deadline expired; prior changes may have applied");
    } else if request.before_tick.saturating_sub(tick.current()) > 120 {
        reason = Some("control window exceeds frozen local scope");
    } else {
        local.probe = Probe::None;
        let mask = match request.control.as_str() {
            "movement-denied" => Some(local.ceiling.mask() & !1),
            "position-hidden" => Some(local.ceiling.mask() & !2),
            "contact-hidden" => Some(local.ceiling.mask() & !4),
            "grants-restored" => Some(local.ceiling.mask()),
            _ => None,
        };
        if let Some(mask) = mask {
            let selected = SessionPolicy(mask);
            if *policy != selected {
                if authority.set_policy(selected).is_err() {
                    reason = Some("policy revision refused");
                } else {
                    *policy = selected;
                }
            }
            if reason.is_none() && !local.enabled {
                let owner = Binding {
                    sequence,
                    before_tick: request.before_tick,
                    started,
                };
                match worker.shutdown_complete() {
                    Some(true) if !local.restoration.adopted() && !local.restoration.active() => {
                        let module = copy_module(&local.module);
                        let expected_build = local.expected_build;
                        let attempt = u64::from(sequence);
                        local.adapter_timing.begin(attempt);
                        let trace = diagnostics.trace(attempt);
                        BootTrace::record(trace.as_ref(), BootPhase::Handoff, None, None, None);
                        let executing_trace = trace.clone();
                        let submitted = local.restoration.start(owner, move || {
                            BootTrace::record(
                                executing_trace.as_ref(),
                                BootPhase::ExecutorEntered,
                                None,
                                None,
                                None,
                            );
                            let config = WorkerConfig {
                                executable: None,
                                expected_build,
                                instance: 1,
                                fuel: 100_000,
                                epochs: 100,
                                startup_timeout: Duration::from_secs(10),
                            };
                            match executing_trace {
                                Some(trace) => Worker::start_observed(module, config, trace),
                                None => Worker::start(module, config),
                            }
                        });
                        BootTrace::record(
                            trace.as_ref(),
                            BootPhase::EnqueueResult,
                            None,
                            None,
                            Some(submitted.is_ok()),
                        );
                        if submitted.is_ok() {
                            local.adapter_timing.accepted();
                        }
                        if submitted.is_err() {
                            reason = Some("verified addon restoration failed");
                        }
                    }
                    Some(false) => reason = Some("addon shutdown failed"),
                    _ => (),
                }
                if reason.is_none() && !local.restoration.adopted() {
                    if local.restoration.active() {
                        let observed = local.restoration.poll(owner, tick.current());
                        if !matches!(&observed, Ok(None))
                            && local.adapter_timing.first_observation()
                        {
                            diagnostics.observe(
                                u64::from(sequence),
                                Instant::now(),
                                Some(tick.current()),
                                match &observed {
                                    Ok(_) => RestorationPhase::FirstHostResult,
                                    Err(restoration::Refusal::Expired) => {
                                        RestorationPhase::ObservedExpired
                                    }
                                    Err(restoration::Refusal::Stopped) => {
                                        RestorationPhase::ObservedStopped
                                    }
                                    Err(restoration::Refusal::Changed) => {
                                        RestorationPhase::ObservedChanged
                                    }
                                    Err(restoration::Refusal::Failed) => {
                                        RestorationPhase::ObservedFailed
                                    }
                                },
                                Some(observed.is_ok()),
                            );
                        }
                        match observed {
                            Ok(Some(replacement)) => {
                                *worker = replacement;
                                diagnostics.observe(
                                    u64::from(sequence),
                                    Instant::now(),
                                    Some(tick.current()),
                                    RestorationPhase::Adopted,
                                    Some(true),
                                );
                                local.resume_after = tick.current().saturating_add(1);
                                lane.seed_overlap_on_next_tick();
                            }
                            Ok(None) => pending = true,
                            Err(refusal) => reason = Some(refusal.reason()),
                        }
                    } else {
                        pending = true;
                    }
                }
                if reason.is_none()
                    && restoration::ready_for_activation(
                        local.restoration.adopted(),
                        worker.incarnation().is_some(),
                        tick.current(),
                        local.resume_after,
                    )
                {
                    local.enabled = true;
                } else if reason.is_none() {
                    pending = true;
                }
            } // Additions are accepted now but applied at the next Collect. Do not
            // report an effective grant until that real boundary has completed.
            if reason.is_none() && authority.policy.mask() != selected.mask() & authority.requested
            {
                pending = true;
            }
        } else if request.control == "addon-disabled" {
            local.enabled = false;
            authority.pending = None;
            worker.request_shutdown();
            match worker.shutdown_complete() {
                Some(true) => (),
                Some(false) => reason = Some("addon shutdown failed"),
                None => pending = true,
            }
        } else if matches!(
            request.control.as_str(),
            "expired-generation" | "bad-second-command" | "bad-worker-reply"
        ) {
            local.probe = match request.control.as_str() {
                "expired-generation" => Probe::StaleInput,
                "bad-second-command" => Probe::Counters,
                _ => Probe::Reply,
            };
            local.probe_until = request.before_tick.saturating_add(64);
        } else if request.control == "worker-interrupted" {
            if let Some(expected) = worker.identity() {
                local.loss = Some(LossArm {
                    target: request.before_tick,
                    expected,
                    selected: None,
                    lost: false,
                    ready: None,
                });
            } else {
                reason = Some("no current owned worker to arm");
            }
        } else if request.control == "fresh-worker-control" {
            let recovered = local.loss.as_ref().is_some_and(|loss| {
                loss.lost
                    && loss.selected.is_some()
                    && loss.ready.is_some_and(|ready| {
                        worker.identity() == Some(ready)
                            && ready.incarnation != loss.expected.incarnation
                    })
                    && loss.selected.is_some_and(|old| {
                        authority.players.values().any(|player| {
                            player.owner == old.owner && player.generation > old.generation
                        })
                    })
            });
            if !recovered {
                pending = true;
            }
        } else {
            reason = Some("unsupported frozen control");
        }
    }
    if reason.is_some() && local.restoration.has_owned_work() {
        local.restoration.cancel(&worker);
    }
    if !pending && reason.is_none() && local.restoration.adopted() {
        // Keep ownership through actual effective-policy completion, not only Ready.
        local.restoration.activated();
        diagnostics.observe(
            u64::from(sequence),
            Instant::now(),
            Some(tick.current()),
            RestorationPhase::EffectiveCompletion,
            Some(true),
        );
    }
    if pending && reason.is_none() {
        local.pending = Some((sequence, request, started));
        return;
    }
    let receipt = Receipt {
        control: request.control.clone(),
        tick: tick.current(),
        evidence_id: format!(
            "host-control-{}-{sequence}-{}",
            std::process::id(),
            tick.current()
        ),
        status: if reason.is_none() {
            "applied"
        } else {
            "unavailable"
        },
        effective_mask: authority.policy.mask(),
        worker_incarnation: worker.incarnation(),
        server_pid: std::process::id(),
        run_id: local.identity[0],
        session_id: local.identity[1],
        process_identity: local.identity[2],
        scope: if request.control == "worker-interrupted" {
            "armedOwnedWorkerLoss"
        } else if request.control == "fresh-worker-control" {
            "recoveryReady"
        } else if matches!(
            request.control.as_str(),
            "expired-generation" | "bad-second-command" | "bad-worker-reply"
        ) {
            "armedHostValidatorFixture"
        } else {
            "nativeHostOperation"
        },
        reason,
    };
    // One outstanding request; failure closes this control channel, never retries effects.
    if local.adapter_timing.matches(u64::from(sequence)) {
        diagnostics.observe(
            u64::from(sequence),
            Instant::now(),
            Some(tick.current()),
            RestorationPhase::NativeSettled,
            Some(reason.is_none()),
        );
    }
    let handed_off = local.replies.try_send((sequence, receipt));
    if local.adapter_timing.matches(u64::from(sequence)) {
        diagnostics.observe(
            u64::from(sequence),
            Instant::now(),
            Some(tick.current()),
            RestorationPhase::ReplyHandoff,
            Some(handed_off.is_ok()),
        );
    }
}

fn drain_restoration(
    mut local: ResMut<LocalControls>,
    worker: Res<Worker>,
    state: Res<State<SessionState>>,
    mut diagnostics: RestorationDiagnostics,
) {
    if *state.get() == SessionState::Closed {
        local.restoration.stop(&worker);
    }
    if local.restoration.draining() {
        let terminal = local.restoration.cleanup(&worker);
        if let Some(clean) = terminal {
            if let Some(attempt) = local.adapter_timing.disposal() {
                diagnostics.observe(
                    attempt,
                    Instant::now(),
                    None,
                    RestorationPhase::DisposalCompleted,
                    Some(clean),
                );
            }
        }
    }
}

/// The only host stop/runner contract. Cancellation latches before any later Update.
pub(in crate::server) fn poll_restoration_stop(world: &mut World) -> Option<bool> {
    if let Some(value) = world
        .get_resource::<RestorationStopRecord>()
        .and_then(|record| record.0.get())
    {
        return Some(value);
    }
    let recorded = world.contains_resource::<RestorationStopRecord>();
    let owned = world.contains_resource::<LocalControls>();
    let observed = if !owned {
        // Absence is inapplicable only when no executor was ever installed.
        Some(!recorded)
    } else {
        let observed = world.resource_scope(|world, mut local: Mut<LocalControls>| {
            let Some(worker) = world.get_resource::<Worker>() else {
                return Some(false);
            };
            local.restoration.stop(worker);
            let terminal = local.restoration.cleanup(worker);
            if let Some(clean) = terminal {
                if let Some(attempt) = local.adapter_timing.disposal() {
                    crate::server::live::restoration_diagnostics::observe_world(
                        world,
                        attempt,
                        Instant::now(),
                        None,
                        RestorationPhase::DisposalCompleted,
                        Some(clean),
                    );
                }
            }
            terminal
        });
        if recorded { observed } else { Some(false) }
    };
    if let Some(mut record) = world.get_resource_mut::<RestorationStopRecord>() {
        record.0.observe(observed)
    } else if owned {
        let mut record = RestorationStopRecord::default();
        let observed = record.0.observe(Some(false));
        world.insert_resource(record);
        observed
    } else {
        observed
    }
}
/// Same-process ordinary construction span only; no identity/path/protected values.
pub(in crate::server) fn restoration_construction_ns(world: &World) -> Option<u64> {
    world
        .get_resource::<LocalControls>()?
        .restoration
        .elapsed_ns()
}

mod adapter_timing {
    #[derive(Default)]
    pub(super) struct Attempt {
        sequence: Option<u64>,
        first: bool,
        disposed: bool,
        accepted: bool,
    }
    impl Attempt {
        pub(super) fn begin(&mut self, sequence: u64) {
            self.sequence = (sequence != 0).then_some(sequence);
            self.first = false;
            self.disposed = false;
            self.accepted = false;
        }
        pub(super) fn accepted(&mut self) {
            self.accepted = true;
        }
        pub(super) fn matches(&self, sequence: u64) -> bool {
            self.sequence == Some(sequence)
        }
        pub(super) fn first_observation(&mut self) -> bool {
            if self.sequence.is_none() || self.first {
                return false;
            }
            self.first = true;
            true
        }
        pub(super) fn disposal(&mut self) -> Option<u64> {
            if self.disposed || !self.accepted {
                return None;
            }
            self.disposed = true;
            self.sequence
        }
    }
}
#[cfg(test)]
mod adapter_timing_tests {
    use super::*;
    use std::sync::{
        Arc,
        atomic::{AtomicU64, Ordering},
        mpsc,
    };

    #[test]
    fn absent_sink_is_noop() {
        BootTrace::record(None, BootPhase::Handoff, None, None, None);
        let mut attempt = adapter_timing::Attempt::default();
        assert!(!attempt.first_observation());
        assert_eq!(attempt.disposal(), None);
    }
    #[test]
    fn incomplete_prefix_does_not_imply_loaded() {
        let mut attempt = adapter_timing::Attempt::default();
        attempt.begin(2);
        attempt.accepted();
        assert!(attempt.first_observation());
        assert!(!attempt.first_observation());
        // This state only gates observation count; it contains no Ready/Loaded flag.
        assert!(attempt.matches(2));
        assert!(!attempt.matches(1));
    }
    #[test]
    fn saturated_sink_preserves_result() {
        let (sender, receiver) = mpsc::sync_channel(1);
        let drops = Arc::new(AtomicU64::new(0));
        let trace = BootTrace::new(2, sender, Arc::clone(&drops));
        let ordinary_result: Result<u8, ()> = Ok(7);
        BootTrace::record(Some(&trace), BootPhase::Handoff, None, None, None);
        BootTrace::record(
            Some(&trace),
            BootPhase::EnqueueResult,
            None,
            None,
            Some(true),
        );
        assert_eq!(ordinary_result, Ok(7));
        assert_eq!(drops.load(Ordering::Relaxed), 1);
        assert_eq!(receiver.try_recv().unwrap().phase, BootPhase::Handoff);
    }
    #[test]
    fn failed_handoff_has_no_constructor_credit() {
        let mut attempt = adapter_timing::Attempt::default();
        attempt.begin(2);
        // Do not call accepted when the original start returns Err.
        assert_eq!(attempt.disposal(), None);
        assert!(attempt.matches(2));
    }
    #[test]
    fn expiry_keeps_original_boundary() {
        // Original production strict-expiry coverage remains in restoration::tests;
        // this checks that telemetry does not replace the activation predicate.
        assert!(!restoration::ready_for_activation(false, true, 19, 19));
        assert!(!restoration::ready_for_activation(true, false, 19, 19));
        assert!(!restoration::ready_for_activation(true, true, 18, 19));
        assert!(restoration::ready_for_activation(true, true, 19, 19));
    }
    #[test]
    fn adoption_completion_and_disposal_are_distinct() {
        assert_ne!(
            RestorationPhase::Adopted,
            RestorationPhase::EffectiveCompletion
        );
        assert_ne!(
            RestorationPhase::NativeSettled,
            RestorationPhase::ReplyHandoff
        );
        let mut attempt = adapter_timing::Attempt::default();
        attempt.begin(2);
        attempt.accepted();
        assert_eq!(attempt.disposal(), Some(2));
        assert_eq!(attempt.disposal(), None);
    }
}
