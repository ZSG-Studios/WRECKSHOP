use std::{
    collections::BTreeMap,
    fs::{File, OpenOptions},
    io::{self, BufWriter, Write},
    path::Path,
    sync::mpsc::{self, Receiver, RecvTimeoutError, SyncSender},
    thread::{self, JoinHandle},
    time::{Duration, Instant},
};

use bevy::prelude::Resource;

// PRIVATE diagnostic sidecar. Serialization and file I/O run only on this
// separately owned thread, never in exchange_inner or its deadline spin.
#[derive(Resource)]
pub(super) struct DeadlineCaptureSelection {
    pub(super) selection: crate::runtime::supervisor::DeadlineSelection,
    pub(super) output: std::path::PathBuf,
}
#[derive(Resource)]
pub(super) struct DeadlineCaptureClaim;

// PRIVATE proposed native-stage persistence schema. This is not a delivery
// receipt and does not replace the ordinary authority row/footer or reader.
#[derive(Resource)]
pub(in crate::server) struct NativeProtocolStageCapture {
    sender: Option<SyncSender<NativeProtocolStageMessage>>,
    writer: Option<JoinHandle<io::Result<()>>>,
}
struct NativeProtocolStageMessage {
    snapshot: Option<(Vec<crate::server::authority::protocol_diagnostics::DeliveryRow>,usize)>,
    issuer_finish_ok: bool,
}
impl NativeProtocolStageCapture {
    pub(super) fn start(path:&Path,capture:CaptureIdentity,pid:u32,birth:u64)->io::Result<Self> {
        if !path.is_absolute() || !matches!(capture.role,crate::shared::diagnostics::Role::Authority) ||
            capture.run_id==0 || capture.session_id==0 || capture.process==0 || pid==0 || birth==0 {
            return Err(io::Error::new(io::ErrorKind::InvalidInput,"native stage capture identity unavailable"));
        }
        let file=OpenOptions::new().write(true).create_new(true).open(path)?;
        let (sender,receiver)=mpsc::sync_channel::<NativeProtocolStageMessage>(1);
        let writer=thread::Builder::new().name("protocol-native-stages".into()).spawn(move || {
            let mut out=BufWriter::new(file);
            writeln!(out,"{{\"kind\":\"protocolNativeStages\",\"schemaVersion\":1,\"run\":\"{}\",\"session\":\"{}\",\"hostProcess\":\"{}\",\"hostPid\":{pid},\"hostBirth\":\"{birth}\",\"clock\":null}}",capture.run_id,capture.session_id,capture.process)?;
            let received=receiver.recv().ok();
            let issuer_finish_ok=received.as_ref().map(|value|value.issuer_finish_ok);
            let snapshot=received.and_then(|value|value.snapshot);
            let available=snapshot.is_some();
            let (rows,dropped)=match snapshot {Some((rows,dropped))=>(rows,Some(dropped)),None=>(Vec::new(),None)};
            if rows.len()>64 {return Err(io::Error::new(io::ErrorKind::InvalidData,"oversized native stage snapshot"));}
            let written=rows.len();
            for (index,row) in rows.into_iter().enumerate() {
                use crate::server::authority::protocol_diagnostics::DeliveryPhase;
                let phase=match row.phase {
                    DeliveryPhase::IssuerRecorded=>"issuer-recorded",DeliveryPhase::IssuerRejected=>"issuer-rejected",
                    DeliveryPhase::IssuerUnavailable=>"issuer-unavailable",DeliveryPhase::AuthenticatedMismatchPrejoin=>"authenticated-mismatch-prejoin",
                    DeliveryPhase::AuthenticationRefused=>"authentication-refused",DeliveryPhase::AlreadyParticipating=>"already-participating",
                    DeliveryPhase::NotAMismatch=>"not-a-mismatch",DeliveryPhase::VersionUnavailable=>"version-unavailable",
                    DeliveryPhase::LookupMatched=>"lookup-matched",DeliveryPhase::LookupMissingOrConsumed=>"lookup-missing-or-consumed",
                    DeliveryPhase::LookupUnavailable=>"lookup-unavailable",DeliveryPhase::FactConstructed=>"fact-constructed",
                    DeliveryPhase::ConstructionUnavailable=>"construction-unavailable",DeliveryPhase::FactQueued=>"fact-queued",
                    DeliveryPhase::FactNotQueued=>"fact-not-queued",
                };
                let binding=match row.binding {
                    Some(value)=>{
                        if !value.evidence_id.strip_prefix("issue-").is_some_and(|suffix|suffix.len()==32 &&
                            suffix.bytes().all(|b|b.is_ascii_digit() || (b'a'..=b'f').contains(&b))) {
                            return Err(io::Error::new(io::ErrorKind::InvalidData,"nonpublic native stage identity"));
                        }
                        format!("{{\"evidenceId\":\"{}\",\"nativeAttempt\":\"{}\",\"player\":\"{}\",\"ordinal\":\"{}\"}}",value.evidence_id,value.native_attempt,value.player,value.ordinal)
                    }
                    None=>"null".into(),
                };
                let tick=row.tick.map(|value|format!("\"{value}\"")).unwrap_or_else(||"null".into());
                writeln!(out,"{{\"kind\":\"protocolNativeStage\",\"stagingOrdinal\":{},\"phase\":\"{phase}\",\"binding\":{binding},\"tick\":{tick},\"clock\":null}}",index+1)?;
            }
            let dropped=dropped.map(|value|format!("\"{value}\"")).unwrap_or_else(||"null".into());
            let issuer=issuer_finish_ok.map(|value|value.to_string()).unwrap_or_else(||"null".into());
            writeln!(out,"{{\"kind\":\"protocolNativeStageEnd\",\"snapshotAvailable\":{available},\"rows\":{written},\"droppedAtCut\":{dropped},\"issuerFinishOk\":{issuer},\"complete\":false,\"reason\":\"authority-footer-delivery-reader-join-unproved\"}}")?;
            out.flush()
        })?;
        Ok(Self {sender:Some(sender),writer:Some(writer)})
    }
    pub(in crate::server) fn submit_after_issuer(mut self,
        snapshot:Option<(Vec<crate::server::authority::protocol_diagnostics::DeliveryRow>,usize)>,issuer_finish_ok:bool)
    {
        // One bounded handoff after app.run and issuer.finish; never retry,
        // block, propagate a diagnostic error or alter the original result.
        if snapshot.as_ref().is_some_and(|(rows,_)|rows.len()>64){return;}
        if let Some(sender)=self.sender.take(){let _=sender.try_send(NativeProtocolStageMessage {snapshot,issuer_finish_ok});}
    }
}
impl Drop for NativeProtocolStageCapture {
    fn drop(&mut self){drop(self.sender.take());drop(self.writer.take());}
}
#[derive(Resource)]
pub(super) struct DeadlineSidecar {
    stop: std::sync::Arc<std::sync::atomic::AtomicBool>,
    writer: Option<JoinHandle<io::Result<()>>>,
}
impl DeadlineSidecar {
    pub(super) fn start(path:&Path,trace:std::sync::Arc<crate::runtime::supervisor::DeadlineTrace>,
        receiver:Receiver<crate::runtime::supervisor::DeadlinePoint>)->io::Result<Self>
    {
        if !path.is_absolute() {return Err(io::Error::new(io::ErrorKind::InvalidInput,"absolute diagnostic sidecar required"));}
        let file=OpenOptions::new().write(true).create_new(true).open(path)?;
        let stop=std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
        let finished=std::sync::Arc::clone(&stop);
        let selection=trace.selection();
        let writer=thread::Builder::new().name("wreck-deadline-sidecar".into()).spawn(move || {
            use std::sync::atomic::Ordering;
            let mut out=BufWriter::new(file);
            writeln!(out,"{{\"kind\":\"deadlineHeader\",\"schemaVersion\":1,\"run\":{},\"session\":{},\"hostPid\":{},\"hostBirth\":\"{}\",\"firstTick\":{},\"lastTick\":{},\"limit\":{},\"clock\":\"host-Instant-offset-from-effective-request-deadline\",\"workerBirth\":\"join-original-native-lifetime-by-pid-incarnation\"}}",
                selection.run,selection.session,selection.host_pid,selection.host_birth,selection.first_tick,selection.last_tick,selection.limit)?;

            let mut written=0u64;
            loop {
                let event=if finished.load(Ordering::Acquire) {
                    match receiver.try_recv(){Ok(event)=>event,Err(_)=>break}
                } else {
                    match receiver.recv_timeout(Duration::from_millis(10)) {
                        Ok(event)=>event,Err(RecvTimeoutError::Timeout)=>continue,Err(RecvTimeoutError::Disconnected)=>break,
                    }
                };
                written+=1;
                let pid=event.worker_pid.map(|value|value.to_string()).unwrap_or_else(||"null".into());
                let observed=event.observed.map(|value|format!("{{\"request\":{},\"tick\":{},\"incarnation\":{},\"session\":{},\"instance\":{},\"owner\":{},\"generation\":{}}}",value.request,value.tick,value.incarnation,value.session,value.instance,value.owner,value.generation)).unwrap_or_else(||"null".into());
                writeln!(out,"{{\"kind\":\"deadlinePoint\",\"sequence\":{written},\"request\":{},\"tick\":{},\"incarnation\":{},\"workerPid\":{pid},\"stage\":\"{}\",\"offsetNs\":\"{}\",\"disposition\":\"{}\",\"observed\":{observed}}}",
                    event.envelope.request,event.envelope.tick,event.envelope.incarnation,event.stage,event.offset_ns,event.disposition)?;
            }
            let (attempted,dropped,local_overflow)=trace.counts();
            let (incarnation,pid,unmatched)=trace.binding();
            writeln!(out,"{{\"kind\":\"deadlineBindingAtCut\",\"incarnation\":{incarnation},\"workerPid\":{pid},\"unmatched\":{unmatched}}}")?;
            // This cut does not synchronize producer quiescence. Missing points
            // and late drains stay Unknown even when the local queue is empty.
            writeln!(out,"{{\"kind\":\"deadlineEnd\",\"written\":{written},\"attemptedAtCut\":{attempted},\"droppedAtCut\":{dropped},\"localOverflowAtCut\":{local_overflow},\"complete\":false,\"reason\":\"owner-cut-producer-quiescence-unproved\"}}")?;
            out.flush()
        })?;
        Ok(Self {stop,writer:Some(writer)})
    }
}
impl Drop for DeadlineSidecar {
    fn drop(&mut self) {
        self.stop.store(true,std::sync::atomic::Ordering::Release);
        // Never let a stalled diagnostic flush block ordinary role shutdown.
        // The detached writer and missing/partial footer prove no quiescence.
        drop(self.writer.take());
    }
}

#[cfg(windows)]
pub(super) fn deadline_host_identity()->io::Result<(u32,u64)> {
    #[repr(C)] #[derive(Default)] struct FileTime {low:u32,high:u32}
    #[link(name="kernel32")]
    unsafe extern "system" {
        fn GetCurrentProcess()->*mut std::ffi::c_void;
        fn GetProcessTimes(handle:*mut std::ffi::c_void,created:*mut FileTime,
            exited:*mut FileTime,kernel:*mut FileTime,user:*mut FileTime)->i32;
    }
    let [mut created,mut exited,mut kernel,mut user]=std::array::from_fn(|_|FileTime::default());
    if unsafe {GetProcessTimes(GetCurrentProcess(),&mut created,&mut exited,&mut kernel,&mut user)}==0 {
        return Err(io::Error::last_os_error());
    }
    let birth=(u64::from(created.high)<<32)|u64::from(created.low);
    if birth==0 {return Err(io::Error::new(io::ErrorKind::InvalidData,"zero Host birth"));}
    Ok((std::process::id(),birth))
}

use super::{
    AcknowledgedContact, CollectedInput, PeerRetirementReason, ProtocolRefusal, ReplyContact,
    TakeApplied, ValidatedWorkerReply, timing::Update,
};
#[cfg(debug_assertions)]
use crate::runtime::supervisor::{BootPhase, BootSample, BootTrace};
#[cfg(debug_assertions)]
use crate::runtime::supervisor::{QualificationObservation, QualificationRefusal};
#[cfg(debug_assertions)]
use std::sync::{
    Arc,
    atomic::{AtomicU64, Ordering},
};

use crate::server::simulation::Direction;
use crate::shared::diagnostics::CaptureIdentity;

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
use super::{
    GameplayTrialFact, TrialApplicationStamp, TrialArrivalKind, TrialCallbackProvenance,
    TrialCollection, TrialDecision, TrialDisposition, TrialInput, TrialLeg, TrialObservation,
    TrialPlannedRelease,
    TrialPriorCallback, TrialRelease, TrialSource,
};

const CAPACITY: usize = 4096;
const FLUSH_INTERVAL: Duration = Duration::from_millis(100);
const DROP_LIMIT: Duration = Duration::from_secs(2);

pub(super) enum AppliedLaneResult {
    Take(TakeApplied),
    Motion {
        request_id: u64,
        before_x_mm: i32,
        after_x_mm: i32,
    },
}

fn action_label(action: crate::shared::networking::Action) -> &'static str {
    use crate::shared::networking::Action;
    match action {
        Action::Take => "take",
        Action::Release => "release",
        Action::Move(-1) => "left",
        Action::Move(1) => "right",
        Action::Move(_) => "otherMove",
    }
}
#[cfg(debug_assertions)]
const BOOT_CAPACITY: usize = 32;

#[derive(Clone, Copy)]
pub(super) struct Snapshot {
    pub body_id: u64,
    pub position_mm: [i32; 3],
    pub owner: Option<u64>,
    pub revision: u64,
    pub contacts: u32,
}

pub(super) struct ActivationTiming {
    pub tick: u64,
    pub elapsed_ns: Option<u64>,
}

pub(super) struct RetirementTiming {
    pub elapsed_ns: Option<u64>,
    pub old_expiry_ns: Option<u64>,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(super) enum TrialEndResult {
    Finished,
    Unfinished,
    Refused,
    Lost,
}

pub(super) enum Observation {
    GamePlayerSlot {
        peer: u64,
        remote_id: u64,
        player: u64,
        epoch: u64,
        slot: u64,
        tick: u64,
    },
    ViewerDisplaySettings {
        tick: u64,
        request: super::FullDisplayRequest,
        accepted: Option<super::FullDisplaySettings>,
        refusal: Option<&'static str>,
    },
    ViewerDisplayScheduled(crate::server::sessions::presentation::FullDisplayDecision),
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    GameplayTrialEnd {
        leg: TrialLeg,
        tick: u64,
        final_tick: u64,
        result: TrialEndResult,
    },
    ViewerDisplay {
        player: u64,
        anchor_tick: u64,
        step: &'static str,
        target_tick: u64,
        tick: u64,
        applied: bool,
    },
    NativeAdmittedPeer {
        peer: u64,
        epoch: u64,
        player: u64,
        timing: ActivationTiming,
        reading: crate::server::authority::peer_timing::NativeReading,
        retirement_ref: Option<u64>,
    },
    ReplacementTransportClosed(super::NativeJoin),
    NativeRetiredPeer {
        retirement: super::PeerRetirement,
        timing: RetirementTiming,
        reading: crate::server::authority::peer_timing::NativeReading,
    },
    ProtocolRefused(ProtocolRefusal),
    ValidatedWorkerReply(ValidatedWorkerReply),
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    GameplayTrial(GameplayTrialFact),
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    GameplayTrialCollected {
        collection: TrialCollection,
        callback_sequence: u64,
    },
    HostInputCollected {
        peer: u64,
        epoch: u64,
        input_sequence: u64,
        target_tick: u64,
        collected_tick: u64,
        source: Option<CollectedInput>,
    },
    AppliedLaneInput {
        source: CollectedInput,
        collected_ref: u64,
        commit_ref: u64,
        tick: u64,
        body_id: u64,
        result: AppliedLaneResult,
    },
    LaneCommit {
        #[cfg(all(windows, debug_assertions))]
        pre_apply_qpc: Option<(i64, i64)>,
        tick: u64,
        request_id: Option<u64>,
        committed_direction: Option<i32>,
        before_x_mm: i32,
        after_x_mm: i32,
        contacts: Option<u32>,
        began: bool,
        ended: bool,
        overlapping: bool,
        snapshot: Option<Snapshot>,
        snapshot_status: &'static str,
    },
    AdmittedPeer {
        peer: u64,
        epoch: u64,
        player: u64,
        timing: Option<ActivationTiming>,
    },
    RetiredPeer {
        tick: u64,
        peer: u64,
        epoch: u64,
        player: u64,
        reason: PeerRetirementReason,
        timeout_seconds: u32,
        idle_milliseconds: Option<u64>,
        timing: Option<RetirementTiming>,
    },
    CommittedCue {
        tick: u64,
        id: u64,
    },
    PublishState {
        peer: u64,
        epoch: u64,
        tick: u64,
        state: Snapshot,
    },
    PublishCue {
        peer: u64,
        epoch: u64,
        tick: u64,
        id: u64,
    },
    Worker {
        tick: u64,
        request_tick: u64,
        exchange_elapsed: Duration,
        worker_pid: Option<u32>,
        request_id: u64,
        incarnation: u64,
        returned_request_id: Option<u64>,
        returned_incarnation: Option<u64>,
        outcome: &'static str,
        failure: Option<WorkerFault>,
    },
    #[cfg(debug_assertions)]
    WorkerQualification(QualificationObservation),
    WorkerReady {
        incarnation: u64,
        pid: u32,
        load_instance: u64,
        loaded_digest: [u8; 32],
        startup: std::time::Duration,
        recovery: Option<std::time::Duration>,
    },
    WorkerLost {
        incarnation: u64,
        pid: Option<u32>,
        failure: WorkerFault,
    },
    WorkerShutdown {
        incarnation: u64,
        pid: u32,
        failure: Option<WorkerFault>,
    },
    WorkerDisabled,
    HostStop {
        tick: u64,
        debt: u64,
        app_exit_code: u8,
        session_closed: bool,
        endpoint_stopped: Option<bool>,
        worker_at_app_exit: Option<bool>,
        worker_shutdown: Option<bool>,
    },
}

pub(super) struct WorkerFault {
    pub(super) kind: &'static str,
    pub(super) exit_code: Option<i32>,
}

impl std::fmt::Display for WorkerFault {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{{\"kind\":\"{}\",\"exitCode\":{}}}",
            self.kind,
            optional(self.exit_code)
        )
    }
}

struct Sequenced {
    sequence: u64,
    observation: Observation,
}

// The capture writer carries this bounded queue ledger on the existing End message.
const PROTOCOL_QUEUE_LIMIT: usize = 8;

struct ProtocolQueueAttempt {
    sequence: u64,
    tick: u64,
    evidence_id: Box<str>,
    queued: bool,
}

struct ProtocolQueueLedger {
    rows: Vec<ProtocolQueueAttempt>,
    overflow: u64,
}

impl ProtocolQueueLedger {
    fn observe(&mut self, sequence: u64, refusal: &ProtocolRefusal) -> Option<&mut ProtocolQueueAttempt> {
        if self.rows.len() == PROTOCOL_QUEUE_LIMIT {
            self.overflow = self.overflow.saturating_add(1);
            return None;
        }
        self.rows.push(ProtocolQueueAttempt {
            sequence,
            tick: refusal.tick,
            evidence_id: refusal.evidence_id.clone(),
            queued: false,
        });
        self.rows.last_mut()
    }

    fn write_footer_member(&self, writer: &mut impl Write) -> io::Result<()> {
        write!(writer, ",\"protocolQueue\":{{\"schemaVersion\":1,\"overflow\":\"{}\",\"rows\":[", self.overflow)?;
        for (index, row) in self.rows.iter().enumerate() {
            if index != 0 {
                writer.write_all(b",")?;
            }
            let outcome = if row.queued { "queued" } else { "dropped" };
            // ProtocolRefused originates from the existing checked ASCII ID constructor.
            write!(writer, "{{\"sequence\":\"{}\",\"tick\":\"{}\",\"evidenceId\":\"{}\",\"outcome\":\"{outcome}\"}}", row.sequence, row.tick, row.evidence_id)?;
        }
        writer.write_all(b"]}")
    }
}

enum WriterMessage {
    Row(Sequenced),
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    TrialCollection {
        callback_sequence: u64,
        sequence: u64,
        collection: TrialCollection,
    },
    Update {
        ordinal: u64,
        sample: Update,
    },
    #[cfg(debug_assertions)]
    BootTiming {
        ordinal: u64,
        attempt: u64,
        phase: &'static str,
        incarnation: Option<u64>,
        worker_pid: Option<u32>,
        success: Option<bool>,
        at_ns: Option<u64>,
        observed_tick: Option<u64>,
        drain_tick: Option<u64>,
        source_drops: u64,
    },
    End {
        protocol_queue: Option<ProtocolQueueLedger>,
        updates_attempted: Option<u64>,
        #[cfg(debug_assertions)]
        boot_counts: Option<(u64, u64)>,
        attempted: u64,
        incomplete_ticks: u64,
        worker_telemetry_drops: u64,
        last_tick: u64,
        stop_complete: bool,
    },
}

#[cfg(debug_assertions)]
pub(super) enum ConstructionObservation {
    Completed,
    Failed,
    Stopped,
    Expired,
    Aborted,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(in crate::server) enum RestorationPhase {
    FirstHostResult,
    ObservedCompleted,
    ObservedExpired,
    ObservedStopped,
    ObservedChanged,
    ObservedFailed,
    ObservedAborted,
    Adopted,
    EffectiveCompletion,
    NativeSettled,
    ReplyHandoff,
    DisposalCompleted,
}

#[cfg(debug_assertions)]
impl RestorationPhase {
    fn wire_name(self) -> &'static str {
        match self {
            Self::FirstHostResult => "firstHostResult",
            Self::ObservedCompleted => "observedCompleted",
            Self::ObservedExpired => "observedExpired",
            Self::ObservedStopped => "observedStopped",
            Self::ObservedChanged => "observedChanged",
            Self::ObservedFailed => "observedFailed",
            Self::ObservedAborted => "observedAborted",
            Self::Adopted => "adopted",
            Self::EffectiveCompletion => "effectiveCompletion",
            Self::NativeSettled => "nativeSettled",
            Self::ReplyHandoff => "replyHandoff",
            Self::DisposalCompleted => "disposalCompleted",
        }
    }
}

#[cfg(debug_assertions)]
fn boot_phase_name(phase: BootPhase) -> &'static str {
    match phase {
        BootPhase::Handoff => "handoff",
        BootPhase::EnqueueResult => "enqueueResult",
        BootPhase::ExecutorEntered => "executorEntered",
        BootPhase::ConstructorEntered => "constructorEntered",
        BootPhase::ConstructorReturned => "constructorReturned",
        BootPhase::SupervisorEntered => "supervisorEntered",
        BootPhase::AttemptStarted => "attemptStarted",
        BootPhase::SpawnReturned => "spawnReturned",
        BootPhase::HandshakeReady => "handshakeReady",
        BootPhase::Loaded => "loaded",
        BootPhase::LoadReturned => "loadReturned",
        BootPhase::AttemptFailed => "attemptFailed",
    }
}

#[cfg(debug_assertions)]
struct BootMailbox {
    sender: SyncSender<BootSample>,
    receiver: Receiver<BootSample>,
    source_drops: Arc<AtomicU64>,
    attempted: u64,
}

#[cfg(debug_assertions)]
impl BootMailbox {
    fn new() -> Self {
        let (sender, receiver) = mpsc::sync_channel(BOOT_CAPACITY);
        Self {
            sender,
            receiver,
            source_drops: Arc::new(AtomicU64::new(0)),
            attempted: 0,
        }
    }
}

#[derive(Resource)]
pub(super) struct Sink {
    origin: Instant,
    identity: CaptureIdentity,
    full_display: Option<std::collections::VecDeque<super::FullDisplaySource>>,
    full_display_armed: Option<[u8; 32]>,
    sender: SyncSender<WriterMessage>,
    handle: Option<JoinHandle<io::Result<()>>>,
    protocol_queue: Option<ProtocolQueueLedger>,
    attempted: u64,
    updates_attempted: Option<u64>,
    collect_refs: BTreeMap<u64, (CollectedInput, u64)>,
    last_collect_ordinal: u64,
    // Bevy resources are Sync. Only the exclusive Sink owner drains this receiver.
    #[cfg(debug_assertions)]
    boot: Option<std::sync::Mutex<BootMailbox>>,
    incomplete_ticks: u64,
    last_tick: u64,
}

impl Sink {
    pub(super) fn deadline_capture_identity(&self)->CaptureIdentity {self.identity}
    pub(super) fn open(
        path: &Path,
        identity: CaptureIdentity,
        timing_path: Option<&Path>,
    ) -> io::Result<Self> {
        let origin = Instant::now();
        let file = OpenOptions::new().write(true).create_new(true).open(path)?;
        let updates = timing_path
            .map(|path| OpenOptions::new().write(true).create_new(true).open(path))
            .transpose()?;
        let updates_attempted = updates.as_ref().map(|_| 0);
        #[cfg(debug_assertions)]
        let boot_path =
            timing_path.map(|path| path.with_extension("").with_extension("boot.jsonl"));
        let (sender, receiver) = mpsc::sync_channel(CAPACITY);
        let handle = thread::Builder::new()
            .name("authority-observations".into())
            .spawn(move || {
                write(
                    file,
                    updates,
                    identity,
                    receiver,
                    #[cfg(debug_assertions)]
                    boot_path,
                )
            })?;
        Ok(Self {
            origin,
            identity,
            full_display: None,
            full_display_armed: None,
            sender,
            handle: Some(handle),
            protocol_queue: None,
            attempted: 0,
            updates_attempted,
            collect_refs: BTreeMap::new(),
            last_collect_ordinal: 0,
            #[cfg(debug_assertions)]
            boot: updates_attempted.map(|_| std::sync::Mutex::new(BootMailbox::new())),
            incomplete_ticks: 0,
            last_tick: 0,
        })
    }

    #[cfg(all(target_os = "windows", debug_assertions))]
    pub(super) fn identity(&self) -> CaptureIdentity {
        self.identity
    }

    /// Convert an observation to this capture's local monotonic clock.
    pub(super) fn elapsed_ns(&self, observed_at: Instant) -> Option<u64> {
        let elapsed = observed_at.checked_duration_since(self.origin)?;
        u64::try_from(elapsed.as_nanos()).ok()
    }

    pub(super) fn record(&mut self, observation: Observation) {
        let _ = self.record_with_ref(observation);
    }

    // Wire only from the reviewed dedicated Protocol setup before any fact is recorded.
    pub(super) fn arm_protocol_queue(&mut self) -> Result<(), &'static str> {
        if self.protocol_queue.is_some() || self.attempted != 0 {
            return Err("Protocol delivery capture was not armed at startup");
        }
        self.protocol_queue = Some(ProtocolQueueLedger {
            rows: Vec::with_capacity(PROTOCOL_QUEUE_LIMIT),
            overflow: 0,
        });
        Ok(())
    }

    pub(super) fn arm_full_display(&mut self, scenario: [u8; 32]) -> Result<(), &'static str> {
        if self.full_display_armed.is_some() || self.attempted != 0 || scenario == [0; 32] {
            return Err("Full provenance capture was not armed at startup");
        }
        self.full_display_armed = Some(scenario);
        self.full_display = Some(std::collections::VecDeque::with_capacity(8192));
        Ok(())
    }

    pub(super) fn take_full_display_sources(
        &mut self,
    ) -> Result<
        (
            CaptureIdentity,
            Option<[u8; 32]>,
            std::collections::VecDeque<super::FullDisplaySource>,
        ),
        &'static str,
    > {
        self.full_display
            .take()
            .map(|sources| (self.identity, self.full_display_armed, sources))
            .ok_or("Full request is unarmed or already consumed")
    }

    pub(super) fn record_with_ref(&mut self, observation: Observation) -> Option<u64> {
        if let Observation::LaneCommit { tick, snapshot, .. } = &observation {
            if snapshot.is_none() || *tick != self.last_tick.saturating_add(1) {
                self.incomplete_ticks += 1;
            }
            self.last_tick = *tick;
        }
        self.attempted += 1;
        // Count even a rejected enqueue. A successful footer will account for
        // the lost rows, and a stopped writer cannot yield a complete footer.
        let source = self.full_display.as_ref().and_then(|_| match &observation {
            Observation::LaneCommit {
                tick,
                snapshot: Some(_),
                ..
            } => Some(super::FullDisplaySource::Commit {
                sequence: self.attempted,
                tick: *tick,
            }),
            Observation::NativeAdmittedPeer {
                peer,
                epoch,
                player,
                timing,
                ..
            } => Some(super::FullDisplaySource::Admission {
                sequence: self.attempted,
                tick: timing.tick,
                peer: *peer,
                epoch: *epoch,
                player: *player,
            }),
            _ => None,
        });
        let protocol_attempt = match (&mut self.protocol_queue, &observation) {
            (Some(ledger), Observation::ProtocolRefused(refusal)) => {
                ledger.observe(self.attempted, refusal)
            }
            _ => None,
        };
        let sent = self.sender.try_send(WriterMessage::Row(Sequenced {
            sequence: self.attempted,
            observation,
        }));
        if let Some(attempt) = protocol_attempt {
            attempt.queued = sent.is_ok();
        }
        sent.ok().map(|()| {
            if let (Some(sources), Some(source)) = (&mut self.full_display, source) {
                if sources.len() == 8192 {
                    sources.pop_front();
                }
                sources.push_back(source);
            }
            self.attempted
        })
    }

    pub(super) fn record_collected(
        &mut self,
        peer: u64,
        epoch: u64,
        input_sequence: u64,
        target_tick: u64,
        collected_tick: u64,
        source: Option<CollectedInput>,
    ) {
        let sequence = self.record_with_ref(Observation::HostInputCollected {
            peer,
            epoch,
            input_sequence,
            target_tick,
            collected_tick,
            source,
        });
        self.remember_collected(source, sequence);
    }

    fn remember_collected(&mut self, source: Option<CollectedInput>, sequence: Option<u64>) {
        if let Some(source) = source {
            let ordinal = source.collect_ordinal;
            if ordinal <= self.last_collect_ordinal {
                self.collect_refs.remove(&ordinal);
                return;
            }
            self.last_collect_ordinal = ordinal;
            if let Some(sequence) = sequence {
                if self.collect_refs.len() == CAPACITY {
                    self.collect_refs.pop_first();
                }
                self.collect_refs.insert(ordinal, (source, sequence));
            }
        }
    }

    pub(super) fn record_applied(
        &mut self,
        source: CollectedInput,
        tick: u64,
        commit_ref: u64,
        body_id: u64,
        result: AppliedLaneResult,
    ) {
        let Some(&(collected, collected_ref)) = self.collect_refs.get(&source.collect_ordinal)
        else {
            return;
        };
        if collected != source || collected_ref >= commit_ref {
            return;
        }
        self.record(Observation::AppliedLaneInput {
            source,
            collected_ref,
            commit_ref,
            tick,
            body_id,
            result,
        });
    }

    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    pub(super) fn record_trial_collection(&mut self, collection: TrialCollection) {
        // Reserve two authority row ordinals and enqueue one bounded item.
        // A rejected enqueue leaves both rows in the normal drop accounting.
        let callback_sequence = self.attempted + 1;
        self.attempted += 2;
        let source = collection.observed.matching_source();
        let sequence = self
            .sender
            .try_send(WriterMessage::TrialCollection {
                callback_sequence,
                sequence: self.attempted,
                collection,
            })
            .ok()
            .map(|()| callback_sequence);
        self.remember_collected(source, sequence);
    }

    pub(super) fn updates_enabled(&self) -> bool {
        self.updates_attempted.is_some()
    }

    #[cfg(debug_assertions)]
    pub(super) fn boot_trace(&mut self, attempt: u64) -> Option<BootTrace> {
        if attempt == 0 {
            return None;
        }
        let boot = self.boot.as_mut()?.get_mut().ok()?;
        Some(BootTrace::new(
            attempt,
            boot.sender.clone(),
            Arc::clone(&boot.source_drops),
        ))
    }

    #[cfg(debug_assertions)]
    fn drain_boot_timing(&mut self, drain_tick: u64) {
        let Some(boot) = self.boot.as_mut().and_then(|boot| boot.get_mut().ok()) else {
            return;
        };
        let origin = self.origin;
        for _ in 0..BOOT_CAPACITY {
            let Ok(sample) = boot.receiver.try_recv() else {
                break;
            };
            let at_ns = sample
                .at
                .checked_duration_since(origin)
                .and_then(|elapsed| u64::try_from(elapsed.as_nanos()).ok());
            boot.attempted += 1;
            let _ = self.sender.try_send(WriterMessage::BootTiming {
                ordinal: boot.attempted,
                attempt: sample.attempt,
                phase: boot_phase_name(sample.phase),
                incarnation: sample.incarnation,
                worker_pid: sample.pid,
                success: sample.success,
                at_ns,
                observed_tick: None,
                drain_tick: Some(drain_tick),
                source_drops: boot.source_drops.load(Ordering::Relaxed),
            });
        }
    }

    /// Project the first actual host observation of the construction result.
    #[cfg(debug_assertions)]
    pub(super) fn record_construction_observation(
        &mut self,
        attempt: u64,
        at: Instant,
        tick: u64,
        result: ConstructionObservation,
    ) {
        let phase = match result {
            ConstructionObservation::Completed => RestorationPhase::ObservedCompleted,
            ConstructionObservation::Failed => RestorationPhase::ObservedFailed,
            ConstructionObservation::Stopped => RestorationPhase::ObservedStopped,
            ConstructionObservation::Expired => RestorationPhase::ObservedExpired,
            ConstructionObservation::Aborted => RestorationPhase::ObservedAborted,
        };
        self.record_restoration_observation(
            attempt,
            at,
            Some(tick),
            phase,
            Some(phase == RestorationPhase::ObservedCompleted),
        );
    }

    #[cfg(debug_assertions)]
    pub(super) fn record_restoration_observation(
        &mut self,
        attempt: u64,
        at: Instant,
        tick: Option<u64>,
        phase: RestorationPhase,
        success: Option<bool>,
    ) {
        if attempt == 0 {
            return;
        }
        let at_ns = self.elapsed_ns(at);
        let Some(boot) = self.boot.as_mut().and_then(|boot| boot.get_mut().ok()) else {
            return;
        };
        boot.attempted += 1;
        let _ = self.sender.try_send(WriterMessage::BootTiming {
            ordinal: boot.attempted,
            attempt,
            phase: phase.wire_name(),
            incarnation: None,
            worker_pid: None,
            success,
            at_ns,
            observed_tick: tick,
            drain_tick: None,
            source_drops: boot.source_drops.load(Ordering::Relaxed),
        });
    }

    pub(super) fn record_update(&mut self, sample: Update) {
        #[cfg(debug_assertions)]
        let drain_tick = sample.committed_after;
        if let Some(attempted) = self.updates_attempted.as_mut() {
            *attempted += 1;
            let _ = self.sender.try_send(WriterMessage::Update {
                ordinal: *attempted,
                sample,
            });
        }
        #[cfg(debug_assertions)]
        self.drain_boot_timing(drain_tick);
    }

    pub(super) fn finish(
        mut self,
        worker_telemetry_drops: u64,
        stop_complete: bool,
    ) -> io::Result<()> {
        #[cfg(debug_assertions)]
        self.drain_boot_timing(self.last_tick);
        #[cfg(debug_assertions)]
        let boot_counts = self
            .boot
            .as_mut()
            .and_then(|boot| boot.get_mut().ok())
            .map(|boot| (boot.attempted, boot.source_drops.load(Ordering::Relaxed)))
            .filter(|&(attempted, lost)| attempted != 0 || lost != 0);
        let sent = self.sender.send(WriterMessage::End {
            protocol_queue: self.protocol_queue.take(),
            attempted: self.attempted,
            updates_attempted: self.updates_attempted,
            #[cfg(debug_assertions)]
            boot_counts,
            incomplete_ticks: self.incomplete_ticks,
            worker_telemetry_drops,
            last_tick: self.last_tick,
            stop_complete,
        });
        self.handle
            .take()
            .expect("observation writer handle")
            .join()
            .map_err(|_| io::Error::other("authority observation writer panicked"))??;
        sent.map_err(|_| io::Error::other("authority observation writer closed"))
    }
}

/// A panic or an early error return skips `finish`. Let the writer drain and
/// flush what it already holds, without ever holding up exit for long.
impl Drop for Sink {
    fn drop(&mut self) {
        let Some(handle) = self.handle.take() else {
            return;
        };
        self.sender = mpsc::sync_channel(1).0;
        let started = Instant::now();
        while !handle.is_finished() && started.elapsed() < DROP_LIMIT {
            thread::sleep(Duration::from_millis(1));
        }
        if !handle.is_finished() || !matches!(handle.join(), Ok(Ok(()))) {
            eprintln!("authority capture ended without a complete flush");
        }
    }
}

fn optional(value: Option<impl std::fmt::Display>) -> impl std::fmt::Display {
    struct Nullable<T>(Option<T>);
    impl<T: std::fmt::Display> std::fmt::Display for Nullable<T> {
        fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
            match &self.0 {
                Some(value) => write!(f, "{value}"),
                None => f.write_str("null"),
            }
        }
    }
    Nullable(value)
}

impl std::fmt::Display for Snapshot {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{{\"bodyId\":{},\"positionMm\":{:?},\"owner\":{},\"revision\":{},\"contacts\":{}}}",
            self.body_id,
            self.position_mm,
            optional(self.owner),
            self.revision,
            self.contacts
        )
    }
}

fn write_digest(writer: &mut impl Write, digest: &[u8; 32]) -> io::Result<()> {
    for byte in digest {
        write!(writer, "{byte:02X}")?;
    }
    Ok(())
}

impl std::fmt::Display for AcknowledgedContact {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{{\"bodyId\":{},\"beginTick\":{},\"cueId\":{}}}",
            self.body_id, self.begin_tick, self.cue_id
        )
    }
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl std::fmt::Display for TrialInput {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            ",\"event\":{},\"formationRef\":{},\"occurrenceRef\":{},\"peer\":{},\"player\":{},\"epoch\":{},\"inputSequence\":{},\"targetTick\":{},\"action\":\"{}\"",
            self.event as u8,
            self.pair.formation,
            self.pair.occurrence,
            self.peer.to_bits(),
            self.player,
            self.epoch,
            self.input_sequence,
            self.target_tick,
            action_label(self.action)
        )
    }
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl std::fmt::Display for TrialSource {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{},\"originalArrivalOrdinal\":{},\"availableTick\":{},\"sourceTick\":{}",
            self.input, self.original_arrival_ordinal, self.available_tick, self.source_tick
        )
    }
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl std::fmt::Display for TrialRelease {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{},\"releaseOrdinal\":{},\"copy\":{},\"plannedReleaseTick\":{},\"actualReleaseTick\":{}",
            self.source,
            self.release_ordinal,
            self.copy as u8,
            self.planned_release_tick,
            self.actual_release_tick
        )
    }
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl std::fmt::Display for TrialPlannedRelease {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{{\"releaseOrdinal\":{},\"plannedReleaseTick\":{}}}",
            self.ordinal, self.tick
        )
    }
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl std::fmt::Display for TrialDisposition {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::ExcludedRetry => "excluded-retry",
            Self::Selected => "selected",
            Self::Coalesced => "coalesced",
            Self::Refused => "refused",
            Self::Cancelled => "cancelled",
        })
    }
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
fn write_trial_header(writer: &mut impl Write, leg: TrialLeg) -> io::Result<()> {
    let leg = match leg {
        TrialLeg::Impaired => "impaired",
        TrialLeg::Zero => "zero",
    };
    write!(writer, ",\"kind\":\"gameplayTrial\",\"leg\":\"{leg}\"")
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
fn write_trial_stamp(
    writer: &mut impl Write,
    stamp: Option<TrialApplicationStamp>,
) -> io::Result<()> {
    write!(
        writer,
        ",\"applicationOrder\":{},\"applicationTick\":{}",
        optional(stamp.map(|observed| observed.order)),
        optional(stamp.map(|observed| observed.tick))
    )
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
fn write_trial(writer: &mut impl Write, fact: GameplayTrialFact) -> io::Result<()> {
    write_trial_header(writer, fact.leg)?;
    write_trial_stamp(writer, fact.stamp)?;
    match fact.observation {
        TrialObservation::RawArrival {
            arrival_ordinal,
            arrival_tick,
            observed,
            provenance,
        } => {
            write!(
                writer,
                ",\"eventKind\":\"rawArrival\",\"arrivalOrdinal\":{arrival_ordinal},\"arrivalTick\":{arrival_tick},\"peer\":{},\"player\":{},\"epoch\":{},\"inputSequence\":{},\"targetTick\":{},\"action\":\"{}\"",
                optional(observed.peer.map(bevy::prelude::Entity::to_bits)),
                optional(observed.player),
                observed.epoch,
                observed.input_sequence,
                observed.target_tick,
                action_label(observed.action)
            )?;
            if let Some(provenance) = provenance {
                let kind = match provenance.kind {
                    TrialArrivalKind::Original => "original",
                    TrialArrivalKind::Retry => "retry",
                };
                write!(
                    writer,
                    ",\"provenance\":\"observed\",\"arrivalKind\":\"{kind}\",\"event\":{},\"formationRef\":{},\"occurrenceRef\":{}",
                    provenance.event as u8, provenance.pair.formation, provenance.pair.occurrence
                )
            } else {
                write!(
                    writer,
                    ",\"provenance\":\"unavailable\",\"arrivalKind\":null"
                )
            }
        }
        TrialObservation::SourceSlot(source) => {
            write!(writer, ",\"eventKind\":\"sourceSlot\"{source}")
        }
        TrialObservation::CancelledUnreleased {
            input,
            original_arrival_ordinal,
        } => write!(
            writer,
            ",\"eventKind\":\"cancelledUnreleased\",\"originalArrivalOrdinal\":{original_arrival_ordinal}{input}"
        ),
        TrialObservation::RetryDisposition {
            input,
            arrival_ordinal,
            original_arrival_ordinal,
            disposition_tick,
            disposition,
        } => write!(
            writer,
            ",\"eventKind\":\"retryDisposition\",\"arrivalOrdinal\":{arrival_ordinal},\"originalArrivalOrdinal\":{original_arrival_ordinal},\"dispositionTick\":{disposition_tick},\"disposition\":\"{disposition}\"{input}"
        ),
        TrialObservation::Decision {
            source,
            decision_tick,
            decision,
        } => {
            let (dropped, original, copy) = match decision {
                TrialDecision::Retained { original, copy } => (false, Some(original), copy),
                TrialDecision::Dropped => (true, None, None),
            };
            write!(
                writer,
                ",\"eventKind\":\"decision\",\"decisionTick\":{decision_tick},\"dropped\":{dropped},\"plannedOriginal\":{},\"plannedCopy\":{}{source}",
                optional(original),
                optional(copy)
            )
        }
        TrialObservation::ScheduledRelease(release) => {
            write!(writer, ",\"eventKind\":\"scheduledRelease\"{release}")
        }
        TrialObservation::Queued {
            release,
            queue_tick,
            last_collected_tick,
        } => write!(
            writer,
            ",\"eventKind\":\"queued\",\"queueTick\":{queue_tick},\"lastCollectedTick\":{last_collected_tick}{release}"
        ),

        TrialObservation::QueueDisposition {
            release,
            disposition_tick,
            disposition,
        } => write!(
            writer,
            ",\"eventKind\":\"queueDisposition\",\"dispositionTick\":{disposition_tick},\"disposition\":\"{disposition}\"{release}"
        ),
    }
}

#[cfg(all(test, debug_assertions, feature = "gameplay-trial"))]
mod trial_writer_tests {
    use super::*;
    use crate::{
        server::{
            authority::trial_observer::OrdinaryContext,
            live::{AuthorityFact, trial_fixture::HostTrial},
        },
        shared::{
            networking::{Action, InputIntent},
            trial::{
                AppendKind, TrialCarrier, TrialLedger, gameplay_fixture::LocalAction, timeline::Leg,
            },
        },
    };
    use bevy::prelude::Entity;

    include!("cases/observations/raw_arrival_serializes_the_actual_original_retry_and_wrong_direction.rs");
    include!("cases/observations/trial_decisions_preserve_drop_copy_and_source.rs");
}

#[cfg(test)]
include!("cases/observations/full_display_settings_writer_uses_retained_values_after_request_shadow_changes.rs");

#[cfg(test)]
include!("cases/observations/lane_commit_preserves_pre_apply_clock_without_motion.rs");

#[cfg(test)]
include!("cases/observations/idle_writer_flushes_rows_before_finish.rs");

#[cfg(test)]
include!("cases/observations/dropped_sink_writes_every_accepted_row.rs");

impl Observation {
    pub(super) fn lane_commit(
        record: &crate::server::simulation::TickRecord,
        contacts: Option<u32>,
        snapshot: Option<Snapshot>,
        snapshot_status: &'static str,
    ) -> Self {
        Self::LaneCommit {
            tick: record.tick,
            request_id: record.request_id,
            committed_direction: record.committed_direction,
            // A fixed-tick boundary exists even when no movement was requested.
            #[cfg(all(windows, debug_assertions))]
            pre_apply_qpc: record.pre_apply_qpc,
            before_x_mm: record.before_x_mm,
            after_x_mm: record.after_x_mm,
            contacts,
            began: record.began,
            ended: record.ended,
            overlapping: record.overlapping,
            snapshot,
            snapshot_status,
        }
    }
}

fn row(writer: &mut impl Write, row: Sequenced) -> io::Result<()> {
    write!(writer, "{{\"sequence\":{}", row.sequence)?;
    match row.observation {
        Observation::GamePlayerSlot {
            peer,
            remote_id,
            player,
            epoch,
            slot,
            tick,
        } => write!(
            writer,
            ",\"kind\":\"gamePlayerSlot\",\"peer\":{peer},\"remoteId\":{remote_id},\"player\":{player},\"epoch\":{epoch},\"slot\":{slot},\"tick\":{tick}"
        )?,
        Observation::NativeAdmittedPeer {
            peer,
            epoch,
            player,
            timing,
            reading,
            retirement_ref,
        } => {
            write!(
                writer,
                ",\"kind\":\"admittedPeer\",\"peer\":{peer},\"epoch\":{epoch},\"player\":{player},\"tick\":{},\"elapsedNs\":{},\"clockInstance\":{},\"clockEpoch\":{}",
                timing.tick,
                optional(timing.elapsed_ns),
                reading.clock.instance,
                reading.clock.epoch
            )?;
            write!(
                writer,
                ",\"nativePoint\":{{\"kind\":\"event-point\",\"bits\":\"{:016X}\",\"clockInstance\":{},\"clockEpoch\":{},\"retirementRef\":{}}}",
                reading.point,
                reading.clock.instance,
                reading.clock.epoch,
                optional(retirement_ref)
            )?;
        }
        Observation::ReplacementTransportClosed(join) => write!(
            writer,
            ",\"kind\":\"replacementTransportClosed\",\"oldPeer\":{},\"oldEpoch\":{},\"newPeer\":{},\"newEpoch\":{},\"player\":{}",
            join.old_peer, join.old_epoch, join.new_peer, join.new_epoch, join.player
        )?,
        Observation::NativeRetiredPeer {
            retirement,
            timing,
            reading,
        } => {
            let reason = match retirement.reason {
                PeerRetirementReason::Clean => "clean",
                PeerRetirementReason::Timeout => "timeout",
                PeerRetirementReason::Replacement => "replacement",
                PeerRetirementReason::Unknown => "unknown",
            };
            write!(
                writer,
                ",\"kind\":\"retiredPeer\",\"tick\":{},\"peer\":{},\"epoch\":{},\"player\":{},\"reason\":\"{reason}\",\"timeoutSeconds\":{},\"idleMilliseconds\":{},\"elapsedNs\":{},\"oldExpiryNs\":{}",
                retirement.tick,
                retirement.peer.to_bits(),
                retirement.epoch,
                retirement.player,
                retirement.timeout_seconds,
                optional(retirement.idle_milliseconds),
                optional(timing.elapsed_ns),
                optional(timing.old_expiry_ns)
            )?;
            write!(
                writer,
                ",\"nativeSnapshot\":{{\"kind\":\"in-force-at-retirement\",\"timerState\":\"active\",\"lastReceiveBits\":\"{:016X}\",\"deadlineBits\":\"{:016X}\",\"clockInstance\":{},\"clockEpoch\":{}}}",
                reading.last_receive, reading.deadline, reading.clock.instance, reading.clock.epoch
            )?;
            write!(
                writer,
                ",\"nativePoint\":{{\"kind\":\"event-point\",\"bits\":\"{:016X}\",\"clockInstance\":{},\"clockEpoch\":{}}}",
                reading.point, reading.clock.instance, reading.clock.epoch
            )?;
        }
        Observation::ViewerDisplaySettings {
            tick,
            request,
            accepted,
            refusal,
        } => {
            use super::FullDisplaySource;
            let (admission, b_peer, b_epoch) = match request.admission {
                FullDisplaySource::Admission {
                    sequence,
                    peer,
                    epoch,
                    ..
                } => (sequence, peer, epoch),
                FullDisplaySource::Commit { .. } => (0, 0, 0),
            };
            let anchor_source = match request.anchor_source {
                FullDisplaySource::Commit { sequence, .. } => sequence,
                FullDisplaySource::Admission { .. } => 0,
            };
            let outcome = if accepted.is_some() {
                "accepted"
            } else {
                "refused"
            };
            write!(
                writer,
                ",\"kind\":\"viewerDisplaySettings\",\"tick\":{tick},\"result\":\"{outcome}\",\"admissionSequence\":{admission},\"anchorSourceSequence\":{anchor_source},\"sourceSha256\":\""
            )?;
            write_digest(writer, &request.source_sha256)?;
            write!(writer, "\",\"scenarioSha256\":\"")?;
            write_digest(writer, &request.scenario_sha256)?;
            write!(writer, "\"")?;
            if let Some(actual) = accepted {
                let [a, b, c] = actual.trigger_ticks;
                let [x, y, z] = actual.fences;
                write!(
                    writer,
                    ",\"viewer\":{},\"anchorTick\":{},\"bPeer\":{b_peer},\"bEpoch\":{b_epoch},\"triggerTicks\":[{a},{b},{c}],\"fences\":[{x},{y},{z}]",
                    actual.viewer_b, actual.anchor
                )?;
            } else if let Some(refusal) = refusal {
                write!(writer, ",\"reason\":\"{refusal}\"")?;
            }
        }
        Observation::ViewerDisplayScheduled(decision) => {
            write!(
                writer,
                ",\"kind\":\"viewerDisplayScheduled\",\"player\":{},\"admissionSequence\":{},\"anchorTick\":{},\"stagedAfterTick\":{},\"targetTick\":{},\"step\":\"{}\"",
                decision.player,
                decision.admission_sequence,
                decision.anchor,
                decision.committed,
                decision.transition.tick,
                decision.transition.step.wire_name()
            )?;
        }
        Observation::ViewerDisplay {
            player,
            anchor_tick,
            step,
            target_tick,
            tick,
            applied,
        } => {
            let outcome = if applied { "applied" } else { "missed" };
            write!(
                writer,
                ",\"kind\":\"viewerDisplay\",\"player\":{player},\"anchorTick\":{anchor_tick},\"step\":\"{step}\",\"targetTick\":{target_tick},\"tick\":{tick},\"outcome\":\"{outcome}\""
            )?;
        }
        Observation::ProtocolRefused(refusal) => {
            write!(
                writer,
                ",\"kind\":\"protocolRefused\",\"tick\":{},\"reason\":\"protocol-mismatch\",\"evidenceId\":\"{}\",\"expectedProjectSha256\":\"",
                refusal.tick, refusal.evidence_id
            )?;
            write_digest(writer, &refusal.expected_project_sha256)?;
            write!(writer, "\",\"observedProjectSha256\":\"")?;
            write_digest(writer, &refusal.observed_project_sha256)?;
            write!(writer, "\"")?;
        }
        Observation::ValidatedWorkerReply(reply) => {
            let direction = match reply.direction {
                Direction::Left => -1,
                Direction::Stationary => 0,
                Direction::Right => 1,
            };
            let (acknowledged, contact) = match reply.acknowledgement {
                ReplyContact::None => (false, None),
                ReplyContact::Acknowledged(contact) => (true, contact),
            };
            write!(
                writer,
                ",\"kind\":\"validatedWorkerReply\",\"tick\":{},\"requestId\":{},\"incarnation\":{},\"direction\":{direction},\"contactAck\":{acknowledged},\"contact\":{}",
                reply.tick,
                reply.request_id,
                reply.incarnation,
                optional(contact)
            )?;
        }
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        Observation::GameplayTrialEnd {
            leg,
            tick,
            final_tick,
            result,
        } => {
            let leg = match leg {
                TrialLeg::Zero => "zero",
                TrialLeg::Impaired => "impaired",
            };
            let result = match result {
                TrialEndResult::Finished => "finished",
                TrialEndResult::Unfinished => "unfinished",
                TrialEndResult::Refused => "refused",
                TrialEndResult::Lost => "lost",
            };
            write!(
                writer,
                ",\"kind\":\"gameplayTrialEnd\",\"leg\":\"{leg}\",\"tick\":{tick},\"finalTick\":{final_tick},\"result\":\"{result}\""
            )?;
        }
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        Observation::GameplayTrial(fact) => write_trial(writer, fact)?,
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        Observation::GameplayTrialCollected {
            collection,
            callback_sequence,
        } => {
            write_trial_header(writer, collection.leg)?;
            write_trial_stamp(writer, collection.stamp)?;
            let (prior, order) = match collection.prior_callback {
                TrialPriorCallback::NoneObserved => ("noneObserved", None),
                TrialPriorCallback::Observed(order) => ("observed", Some(order)),
                TrialPriorCallback::Unavailable => ("unavailable", None),
            };
            write!(
                writer,
                ",\"eventKind\":\"collected\",\"collectedTick\":{},\"callbackRef\":{callback_sequence},\"priorCallbackStatus\":\"{prior}\",\"priorCallbackApplicationOrder\":{}",
                collection.observed.collected_tick,
                optional(order)
            )?;
            match collection.provenance {
                TrialCallbackProvenance::Release(release) => {
                    write!(writer, ",\"provenance\":\"observed\"{release}")?;
                }
                TrialCallbackProvenance::Unavailable => {
                    write!(writer, ",\"provenance\":\"unavailable\"")?;
                }
            }
        }
        Observation::HostInputCollected {
            peer,
            epoch,
            input_sequence,
            target_tick,
            collected_tick,
            source,
        } => {
            write!(
                writer,
                ",\"kind\":\"host_input_collected\",\"peer\":{peer},\"epoch\":{epoch},\"inputSequence\":{input_sequence},\"targetTick\":{target_tick},\"collectedTick\":{collected_tick}"
            )?;
            if let Some(source) = source {
                write!(
                    writer,
                    ",\"collectOrdinal\":{},\"player\":{},\"action\":\"{}\"",
                    source.collect_ordinal,
                    source.player,
                    action_label(source.action)
                )?;
            }
        }
        Observation::AppliedLaneInput {
            source,
            collected_ref,
            commit_ref,
            tick,
            body_id,
            result,
        } => {
            write!(
                writer,
                ",\"kind\":\"appliedLaneInput\",\"peer\":{},\"epoch\":{},\"player\":{},\"inputSequence\":{},\"targetTick\":{},\"action\":\"{}\",\"collectOrdinal\":{},\"collectedRef\":{collected_ref},\"commitRef\":{commit_ref},\"tick\":{tick},\"bodyId\":{body_id}",
                source.peer.to_bits(),
                source.epoch,
                source.player,
                source.input_sequence,
                source.target_tick,
                action_label(source.action),
                source.collect_ordinal
            )?;
            match result {
                AppliedLaneResult::Take(take) => write!(
                    writer,
                    ",\"beforeOwner\":{},\"afterOwner\":{},\"beforeRevision\":{},\"afterRevision\":{}",
                    optional(take.before_owner),
                    optional(take.after_owner),
                    take.before_revision,
                    take.after_revision
                )?,
                AppliedLaneResult::Motion {
                    request_id,
                    before_x_mm,
                    after_x_mm,
                } => write!(
                    writer,
                    ",\"requestId\":{request_id},\"beforeXMm\":{before_x_mm},\"afterXMm\":{after_x_mm}"
                )?,
            }
        }
        Observation::LaneCommit {
            #[cfg(all(windows, debug_assertions))]
            pre_apply_qpc,
            tick,
            request_id,
            committed_direction,
            before_x_mm,
            after_x_mm,
            contacts,
            began,
            ended,
            overlapping,
            snapshot,
            snapshot_status,
        } => {
            write!(
                writer,
                ",\"kind\":\"laneCommit\",\"tick\":{tick},\"requestId\":{},\"committedDirection\":{},\"beforeXMm\":{before_x_mm},\"afterXMm\":{after_x_mm},\"contacts\":{},\"began\":{began},\"ended\":{ended},\"overlapping\":{overlapping},\"snapshot\":{},\"snapshotStatus\":\"{snapshot_status}\"",
                optional(request_id),
                optional(committed_direction),
                optional(contacts),
                optional(snapshot)
            )?;
            #[cfg(all(windows, debug_assertions))]
            if let Some((sample, hz)) = pre_apply_qpc {
                write!(
                    writer,
                    ",\"preApplyQpc\":{sample},\"preApplyQpcHz\":{hz}"
                )?;
            }
        }
        Observation::AdmittedPeer {
            peer,
            epoch,
            player,
            timing,
        } => {
            write!(
                writer,
                ",\"kind\":\"admittedPeer\",\"peer\":{peer},\"epoch\":{epoch},\"player\":{player}"
            )?;
            if let Some(timing) = timing {
                write!(
                    writer,
                    ",\"tick\":{},\"elapsedNs\":{}",
                    timing.tick,
                    optional(timing.elapsed_ns)
                )?;
            }
        }
        Observation::RetiredPeer {
            tick,
            peer,
            epoch,
            player,
            reason,
            timeout_seconds,
            idle_milliseconds,
            timing,
        } => {
            let reason = match reason {
                PeerRetirementReason::Clean => "clean",
                PeerRetirementReason::Timeout => "timeout",
                PeerRetirementReason::Replacement => "replacement",
                PeerRetirementReason::Unknown => "unknown",
            };
            write!(
                writer,
                ",\"kind\":\"retiredPeer\",\"tick\":{tick},\"peer\":{peer},\"epoch\":{epoch},\"player\":{player},\"reason\":\"{reason}\",\"timeoutSeconds\":{timeout_seconds},\"idleMilliseconds\":{}",
                optional(idle_milliseconds)
            )?;
            if let Some(timing) = timing {
                write!(
                    writer,
                    ",\"elapsedNs\":{},\"oldExpiryNs\":{}",
                    optional(timing.elapsed_ns),
                    optional(timing.old_expiry_ns)
                )?;
            }
        }
        Observation::CommittedCue { tick, id } => {
            write!(
                writer,
                ",\"kind\":\"committedCue\",\"tick\":{tick},\"id\":{id}"
            )?;
        }
        Observation::PublishState {
            peer,
            epoch,
            tick,
            state,
        } => {
            write!(
                writer,
                ",\"kind\":\"publishState\",\"peer\":{peer},\"epoch\":{epoch},\"tick\":{tick},\"state\":{state}"
            )?;
        }
        Observation::PublishCue {
            peer,
            epoch,
            tick,
            id,
        } => {
            write!(
                writer,
                ",\"kind\":\"publishCue\",\"peer\":{peer},\"epoch\":{epoch},\"tick\":{tick},\"id\":{id}"
            )?;
        }
        Observation::Worker {
            tick,
            request_tick,
            exchange_elapsed,
            worker_pid,
            request_id,
            incarnation,
            returned_request_id,
            returned_incarnation,
            outcome,
            failure,
        } => {
            write!(
                writer,
                ",\"kind\":\"worker\",\"tick\":{tick},\"requestTick\":{request_tick},\"exchangeElapsedNs\":{},\"workerPid\":{},\"requestId\":{request_id},\"incarnation\":{incarnation},\"returnedRequestId\":{},\"returnedIncarnation\":{},\"outcome\":\"{outcome}\",\"failure\":{}",
                exchange_elapsed.as_nanos(),
                optional(worker_pid),
                optional(returned_request_id),
                optional(returned_incarnation),
                optional(failure)
            )?;
        }
        #[cfg(debug_assertions)]
        Observation::WorkerQualification(event) => {
            let (outcome, refusal, exit_code, failure, os_error_kind) = match event.result {
                Ok(code) => ("exited", None, code, None, None),
                Err(QualificationRefusal::Expired) => {
                    ("refused", Some("expired"), None, None, None)
                }
                Err(QualificationRefusal::Stopped) => {
                    ("refused", Some("stopped"), None, None, None)
                }
                Err(QualificationRefusal::AlreadyExited(code)) => {
                    ("refused", Some("alreadyExited"), code, None, None)
                }
                Err(QualificationRefusal::Transport(fault)) => (
                    "refused",
                    Some("transport"),
                    None,
                    Some(super::worker_fault(fault)),
                    None,
                ),
                Err(QualificationRefusal::Os(kind)) => {
                    ("refused", Some("os"), None, None, Some(format!("{kind:?}")))
                }
                Err(QualificationRefusal::UnconfirmedExit) => {
                    ("refused", Some("unconfirmedExit"), None, None, None)
                }
            };
            write!(
                writer,
                ",\"kind\":\"workerQualification\",\"tick\":{},\"requestId\":{},\"requestedIncarnation\":{},\"incarnation\":{},\"workerPid\":{},\"outcome\":\"{outcome}\",\"exitCode\":{},\"refusal\":{},\"failure\":{},\"osErrorKind\":{}",
                event.envelope.tick,
                event.envelope.request,
                event.envelope.incarnation,
                event.identity.incarnation,
                event.identity.pid,
                optional(exit_code),
                optional(refusal.map(|value| format!("\"{value}\""))),
                optional(failure),
                optional(os_error_kind.map(|value| format!("\"{value}\"")))
            )?;
        }
        Observation::WorkerReady {
            incarnation,
            pid,
            load_instance,
            loaded_digest,
            startup,
            recovery,
        } => {
            write!(
                writer,
                ",\"kind\":\"workerReady\",\"incarnation\":{incarnation},\"workerPid\":{pid},\"startupNs\":{},\"recoveryNs\":{}",
                startup.as_nanos(),
                optional(recovery.map(|time| time.as_nanos()))
            )?;
            write!(writer, ",\"instanceId\":\"{load_instance}\",\"loadedModuleSha256\":\"")?;
            write_digest(writer, &loaded_digest)?;
            writer.write_all(b"\"")?;
        }
        Observation::WorkerLost {
            incarnation,
            pid,
            failure,
        } => {
            write!(
                writer,
                ",\"kind\":\"workerLost\",\"incarnation\":{incarnation},\"workerPid\":{},\"failure\":{failure}",
                optional(pid)
            )?;
        }
        Observation::WorkerShutdown {
            incarnation,
            pid,
            failure,
        } => {
            let clean = failure.is_none();
            write!(
                writer,
                ",\"kind\":\"workerShutdown\",\"incarnation\":{incarnation},\"workerPid\":{pid},\"clean\":{clean},\"failure\":{}",
                optional(failure)
            )?;
        }
        Observation::WorkerDisabled => {
            write!(writer, ",\"kind\":\"workerDisabled\"")?;
        }
        Observation::HostStop {
            tick,
            debt,
            app_exit_code,
            session_closed,
            endpoint_stopped,
            worker_at_app_exit,
            worker_shutdown,
        } => {
            write!(
                writer,
                ",\"kind\":\"hostStop\",\"tick\":{tick},\"debt\":{debt},\"appExitCode\":{app_exit_code},\"sessionClosed\":{session_closed},\"endpointStopped\":{},\"workerAtAppExit\":{},\"workerShutdown\":{}",
                optional(endpoint_stopped),
                optional(worker_at_app_exit),
                optional(worker_shutdown)
            )?;
        }
    }
    writeln!(writer, "}}")
}

#[cfg(debug_assertions)]
impl std::fmt::Display for super::timing::ProbeValue {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{{\"contextEntity\":{},\"probeEntity\":{},\"bodyHandle\":{:?},\"xMetres\":{},\"lastReportedSubsteps\":{}}}",
            self.context_entity,
            self.probe_entity,
            self.body_handle,
            self.x_metres,
            self.last_reported_substeps,
        )
    }
}

#[cfg(debug_assertions)]
impl std::fmt::Display for super::timing::ProbePoint {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{{\"offsetNs\":{},\"sample\":{}}}",
            optional(self.offset_ns),
            self.sample,
        )
    }
}

impl std::fmt::Display for crate::server::simulation::DriverSample {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        use crate::server::{sessions::SessionState, simulation::DriverMode};

        let phase = match self.phase {
            SessionState::Idle => "Idle",
            SessionState::Open => "Open",
            SessionState::Closed => "Closed",
        };
        let mode = match self.mode {
            DriverMode::Shared => "Shared",
            DriverMode::Solo => "Solo",
            DriverMode::Unbound => "Unbound",
        };
        write!(
            f,
            concat!(
                "{{\"sessionPhase\":\"{phase}\",\"sessionMode\":\"{mode}\",\"sharedEndpoints\":{},",
                "\"clockOriginNs\":{},\"sampleNs\":{},\"pausedElapsedNs\":{},",
                "\"paused\":{},\"admittedVisits\":{}}}"
            ),
            self.shared_endpoints,
            optional(self.origin.map(|elapsed| elapsed.as_nanos())),
            optional(self.sampled_elapsed.map(|elapsed| elapsed.as_nanos())),
            optional(self.paused_elapsed.map(|elapsed| elapsed.as_nanos())),
            optional(self.paused),
            self.admitted_visits,
            phase = phase,
            mode = mode,
        )
    }
}

fn update_row(writer: &mut impl Write, ordinal: u64, sample: Update) -> io::Result<()> {
    write!(
        writer,
        concat!(
            "{{\"kind\":\"authorityUpdate\",\"update\":{},\"startNs\":{},\"startIntervalNs\":{},",
            "\"receiveEndOffsetNs\":{},\"fixedBeforeOffsetNs\":{},\"fixedAfterOffsetNs\":{},",
            "\"sendEndOffsetNs\":{},\"updateEndOffsetNs\":{},\"sleepRequestedNs\":{},",
            "\"sleepActualNs\":{},\"due\":{},\"committedBefore\":{},\"committedAfter\":{},",
            "\"timelineBefore\":{},\"timelineAfter\":{},\"fixedStarted\":{},\"fixedFinished\":{},",
            "\"realElapsedBeforeNs\":{},\"realElapsedAfterNs\":{},",
            "\"fixedOverstepBeforeNs\":{},\"fixedOverstepAfterNs\":{},\"driver\":{},"
        ),
        ordinal,
        optional(sample.start_ns),
        optional(sample.start_interval_ns),
        optional(sample.receive_end_offset_ns),
        optional(sample.fixed_before_offset_ns),
        optional(sample.fixed_after_offset_ns),
        optional(sample.send_end_offset_ns),
        sample.update_end_offset_ns,
        optional(sample.sleep_requested_ns),
        optional(sample.sleep_actual_ns),
        sample.due,
        sample.committed_before,
        sample.committed_after,
        sample.timeline_before,
        sample.timeline_after,
        sample.fixed_started,
        sample.fixed_finished,
        sample.real_before_ns,
        sample.real_after_ns,
        sample.overstep_before_ns,
        sample.overstep_after_ns,
        optional(sample.driver),
    )?;
    #[cfg(debug_assertions)]
    write!(
        writer,
        concat!(
            "\"probeArmed\":{},\"probeBefore2d\":{},\"probeAfter2d\":{},",
            "\"probeBefore3d\":{},\"probeAfter3d\":{},"
        ),
        sample.probes.armed,
        optional(sample.probes.before.two_d),
        optional(sample.probes.after.two_d),
        optional(sample.probes.before.three_d),
        optional(sample.probes.after.three_d),
    )?;
    #[cfg(all(debug_assertions, target_os = "windows"))]
    if let Some([first, last]) = sample.probes.h11_qpc {
        write!(writer, "\"h11BeginQpc\":{first},\"h11ResumeQpc\":{last},")?;
    }
    #[cfg(all(debug_assertions, target_os = "windows"))]
    if let Some([anchor, began, resumed]) = sample.probes.h11_hold_ns {
        write!(
            writer,
            "\"h11Hold\":{{\"anchorNs\":{anchor},\"beganNs\":{began},\"resumedNs\":{resumed}}},"
        )?;
    }
    write!(writer, "\"fixedPhases\":[")?;
    for (index, fixed) in sample.fixed_phases.iter().enumerate() {
        if index != 0 {
            write!(writer, ",")?;
        }
        write!(
            writer,
            concat!(
                "{{\"visit\":{},\"tick\":{},\"timelineTick\":{},\"beginOffsetNs\":{},",
                "\"collectEndOffsetNs\":{},\"prepareEndOffsetNs\":{},\"exchangeEndOffsetNs\":{},",
                "\"exchangeResults\":{},\"decideEndOffsetNs\":{},\"simulateEndOffsetNs\":{},",
                "\"writeback2dEndOffsetNs\":{},\"step3dEndOffsetNs\":{},\"writeback3dEndOffsetNs\":{},",
                "\"finishEndOffsetNs\":{},\"publishEndOffsetNs\":{},\"endOffsetNs\":{}"
            ),
            index + 1,
            optional(fixed.tick),
            optional(fixed.timeline_tick),
            optional(fixed.begin),
            optional(fixed.collect_end),
            optional(fixed.prepare_end),
            optional(fixed.exchange_end),
            optional(fixed.exchange_results),
            optional(fixed.decide_end),
            optional(fixed.simulate_end),
            optional(fixed.writeback_2d_end),
            optional(fixed.step_3d_end),
            optional(fixed.writeback_3d_end),
            optional(fixed.finish_end),
            optional(fixed.publish_end),
            optional(fixed.end),
        )?;
        #[cfg(debug_assertions)]
        write!(
            writer,
            ",\"probeBefore2d\":{},\"probeAfter2d\":{},\"probeBefore3d\":{},\"probeAfter3d\":{}",
            optional(fixed.probes.before_2d),
            optional(fixed.probes.after_2d),
            optional(fixed.probes.before_3d),
            optional(fixed.probes.after_3d),
        )?;
        write!(writer, "}}")?;
    }
    writeln!(writer, "]}}")
}

#[cfg(debug_assertions)]
struct BootSidecar {
    path: Option<std::path::PathBuf>,
    output: Option<BufWriter<File>>,
    written: u64,
}

#[cfg(debug_assertions)]
impl BootSidecar {
    fn output(&mut self, identity: CaptureIdentity) -> Option<&mut BufWriter<File>> {
        if let Some(path) = self.path.take() {
            self.output = OpenOptions::new().write(true).create_new(true).open(path).ok()
                .map(BufWriter::new)
                .and_then(|mut output| {
                    writeln!(
                        output,
                        "{{\"kind\":\"hostBootTimingCapture\",\"schemaVersion\":1,\"runId\":{},\"sessionId\":{},\"process\":{},\"role\":\"authority\",\"clock\":\"hostRecorderMonotonic\",\"elapsedUnit\":\"ns\"}}",
                        identity.run_id, identity.session_id, identity.process
                    ).ok()?;
                    Some(output)
                });
        }
        self.output.as_mut()
    }
}

fn write(
    file: File,
    updates: Option<File>,
    identity: CaptureIdentity,
    receiver: Receiver<WriterMessage>,
    #[cfg(debug_assertions)] boot_path: Option<std::path::PathBuf>,
) -> io::Result<()> {
    let mut writer = BufWriter::new(file);
    writeln!(
        writer,
        "{{\"kind\":\"authorityCapture\",\"schemaVersion\":1,\"runId\":{},\"sessionId\":{},\"process\":{}}}",
        identity.run_id, identity.session_id, identity.process
    )?;
    let mut updates = updates.map(BufWriter::new).and_then(|mut output| {
        writeln!(
            output,
            "{{\"kind\":\"authorityUpdateCapture\",\"schemaVersion\":1,\"runId\":{},\"sessionId\":{},\"process\":{}}}",
            identity.run_id, identity.session_id, identity.process
        )
        .ok()?;
        Some(output)
    });
    let mut updates_written = 0;
    #[cfg(debug_assertions)]
    let mut boot = BootSidecar {
        path: boot_path,
        output: None,
        written: 0,
    };
    let mut written = 0;
    let mut flushed = Instant::now();
    loop {
        // Rows must not wait in memory for more rows: a faulted Host stops
        // producing them while it keeps running.
        if flushed.elapsed() >= FLUSH_INTERVAL {
            writer.flush()?;
            if updates.as_mut().is_some_and(|output| output.flush().is_err()) {
                updates = None;
            }
            flushed = Instant::now();
        }
        let message = match receiver.recv_timeout(FLUSH_INTERVAL) {
            Ok(message) => message,
            Err(RecvTimeoutError::Timeout) => continue,
            Err(RecvTimeoutError::Disconnected) => break,
        };
        match message {
            WriterMessage::Row(record) => {
                let flush = matches!(
                    &record.observation,
                    Observation::ProtocolRefused(_)
                        | Observation::ViewerDisplay { .. }
                        | Observation::ViewerDisplaySettings { .. }
                        | Observation::GamePlayerSlot { .. }
                        | Observation::ReplacementTransportClosed(_)
                );
                row(&mut writer, record)?;
                written += 1;
                if flush {
                    writer.flush()?;
                }
            }
            #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
            WriterMessage::TrialCollection {
                callback_sequence,
                sequence,
                collection,
            } => {
                let observed = collection.observed;
                row(
                    &mut writer,
                    Sequenced {
                        sequence: callback_sequence,
                        observation: Observation::HostInputCollected {
                            peer: observed.peer.to_bits(),
                            epoch: observed.epoch,
                            input_sequence: observed.input_sequence,
                            target_tick: observed.target_tick,
                            collected_tick: observed.collected_tick,
                            source: observed.matching_source(),
                        },
                    },
                )?;
                row(
                    &mut writer,
                    Sequenced {
                        sequence,
                        observation: Observation::GameplayTrialCollected {
                            collection,
                            callback_sequence,
                        },
                    },
                )?;
                written += 2;
            }
            WriterMessage::Update { ordinal, sample } => {
                if let Some(output) = updates.as_mut() {
                    if update_row(output, ordinal, sample).is_ok() {
                        updates_written += 1;
                    } else {
                        // Keep the gameplay capture independent of timing-file I/O failure.
                        updates = None;
                    }
                }
            }
            #[cfg(debug_assertions)]
            WriterMessage::BootTiming {
                ordinal,
                attempt,
                phase,
                incarnation,
                worker_pid,
                success,
                at_ns,
                observed_tick,
                drain_tick,
                source_drops,
            } => {
                if let Some(output) = boot.output(identity) {
                    let status = writeln!(
                        output,
                        "{{\"kind\":\"hostBootTiming\",\"bootOrdinal\":{ordinal},\"attempt\":{attempt},\"phase\":\"{phase}\",\"elapsedNs\":{},\"observedTick\":{},\"drainTick\":{},\"incarnation\":{},\"workerPid\":{},\"success\":{},\"sourceDropsObserved\":{source_drops}}}",
                        optional(at_ns),
                        optional(observed_tick),
                        optional(drain_tick),
                        optional(incarnation),
                        optional(worker_pid),
                        optional(success)
                    ).and_then(|()| output.flush());
                    if status.is_ok() {
                        boot.written += 1;
                    } else {
                        boot.output = None;
                    }
                }
            }
            WriterMessage::End {
                protocol_queue,
                attempted,
                updates_attempted,
                #[cfg(debug_assertions)]
                boot_counts,
                incomplete_ticks,
                worker_telemetry_drops,
                last_tick,
                stop_complete,
            } => {
                let dropped = attempted - written;
                let complete = dropped == 0
                    && incomplete_ticks == 0
                    && worker_telemetry_drops == 0
                    && last_tick != 0
                    && stop_complete;
                write!(
                    writer,
                    "{{\"kind\":\"end\",\"attempted\":{attempted},\"written\":{written},\"droppedRecords\":{dropped},\"incompleteTicks\":{incomplete_ticks},\"workerTelemetryDrops\":{worker_telemetry_drops},\"lastTick\":{last_tick},\"stopComplete\":{stop_complete},\"complete\":{complete}"
                )?;
                if let Some(ledger) = protocol_queue {
                    ledger.write_footer_member(&mut writer)?;
                }
                writer.write_all(b"}\n")?;
                writer.flush()?;
                if let (Some(mut output), Some(attempted)) = (updates, updates_attempted) {
                    let dropped = attempted - updates_written;
                    // A timing-file failure must not change the gameplay stop verdict.
                    let _ = writeln!(
                        output,
                        "{{\"kind\":\"end\",\"attempted\":{attempted},\"written\":{updates_written},\"droppedRecords\":{dropped}}}"
                    )
                    .and_then(|()| output.flush());
                }
                #[cfg(debug_assertions)]
                if let Some((attempted, source_drops)) = boot_counts {
                    let written = boot.written;
                    if let Some(output) = boot.output(identity) {
                        let writer_drops = attempted - written;
                        let _ = writeln!(
                            output,
                            "{{\"kind\":\"hostBootTimingEnd\",\"attempted\":{attempted},\"written\":{written},\"writerDrops\":{writer_drops},\"sourceDropsObserved\":{source_drops}}}"
                        ).and_then(|()| output.flush());
                    }
                }
                return Ok(());
            }
        }
    }
    writer.flush()
}

#[cfg(test)]
include!("cases/observations/persistence_unarmed_footer_preserves_ordinary_bytes.rs");
#[cfg(test)]
include!("cases/observations/protocol_queue_ledger_bounds_and_serializes_attempts.rs");
#[cfg(test)]
include!("cases/observations/native_protocol_stages_serialize_bounded_snapshot_as_incomplete.rs");
#[cfg(test)]
include!("cases/observations/native_protocol_stage_missing_snapshot_retains_unknowns.rs");
#[cfg(test)]
include!("cases/observations/protocol_queue_fixture.rs");
#[cfg(test)]
include!("cases/observations/protocol_queue_arm_preserves_ordinary_rows.rs");
#[cfg(test)]
include!("cases/observations/protocol_queue_distinguishes_full_disconnected_and_unarmed.rs");
#[cfg(test)]
include!("cases/observations/protocol_queue_ninth_attempt_does_not_drop_capture_row.rs");
#[cfg(test)]
include!("cases/observations/protocol_queue_footer_handoff_retains_actual_loss.rs");

#[cfg(test)]
include!("cases/observations/native_protocol_stage_refuses_invalid_id_and_occupied_output.rs");
