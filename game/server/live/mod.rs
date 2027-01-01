use std::{
    collections::VecDeque,
    env,
    path::PathBuf,
    time::{Duration, Instant},
};

use bevy::{ecs::message::MessageCursor, prelude::*};
use lightyear::prelude::{
    Disconnected, DisconnectedReason, LinkOf, PeerId, RemoteId,
    server::{ClientOf, NetcodeConfig, NetcodeServer, Started, Stopped},
};

use crate::{
    runtime::{
        bindings::{Record, live::Envelope},
        launch::ServerConfig,
        selection::Module,
    },
    shared::{
        diagnostics::{CaptureIdentity, Recorder, Role},
        networking::{
            self, PublishCue, PublishOutcome, PublishState,
            connection::{CONNECTION_TIMEOUT_SECONDS, PROTOCOL_ID, ServerCredentials},
        },
        physics::lane::Lane,
    },
};

use super::{
    authority::poll_restoration_stop,
    sessions::SessionState,
    simulation::{Direction, Phase, Tick},
};

use super::authority::peer_timing::{NativeJoin, NativeReading, NativeRefs};
#[cfg(all(target_os = "windows", debug_assertions))]
pub(crate) mod full_display_handoff;
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(crate) mod gameplay;
mod observations;
pub(super) use observations::NativeProtocolStageCapture;
#[cfg(all(target_os = "windows", debug_assertions))]
pub(super) mod ordinary_full;
pub(in crate::server) mod restoration_diagnostics;
mod timing;
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(in crate::server) mod trial_application;
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
mod trial_fixture;
pub(crate) mod worker;
pub(crate) use crate::server::sessions::presentation::{
    FullDisplayRequest, FullDisplaySettings, FullDisplaySource,
};
use observations::{ActivationTiming, Observation, RetirementTiming, Sink, Snapshot, WorkerFault};
use worker::{ExchangeResult, REPLY_BUDGET, Telemetry, Worker, WorkerConfig};

const STARTUP_TIMEOUT: Duration = Duration::from_secs(10);
const PACE: Duration = Duration::from_millis(1);
/// Covers what the supervisor's stop bound leaves out: the operating system's
/// time to end the worker process (`terminate` and `lifetime.finish` when the
/// supervised worker drops) and thread scheduling. The size is a judgement, not
/// a measurement: room for a loaded machine, and the Host still exits within
/// about one second.
const STOP_MARGIN: Duration = Duration::from_millis(200);
/// The one deadline for worker shutdown and restoration when the Host exits.
const HOST_STOP_WAIT: Duration = crate::runtime::supervisor::STOP_BOUND.saturating_add(STOP_MARGIN);
pub(in crate::server) const MOVEMENT_FUEL: u64 = 100_000;
/// Twice this many 10 ms epochs must stay below the supervisor's silence limit.
pub(in crate::server) const MOVEMENT_EPOCHS: u64 = 10;

#[derive(Message)]
pub(crate) struct PreparedExchange {
    pub(crate) envelope: Envelope,
    pub(crate) record: Record,
}

/// Written only by Daybreak's local qualification hook alongside the request.
#[cfg(debug_assertions)]
#[derive(Message)]
pub(in crate::server) struct QualifyOwnedWorkerLoss(Envelope);

#[cfg(debug_assertions)]
impl QualifyOwnedWorkerLoss {
    pub(in crate::server) fn for_prepared(envelope: Envelope) -> Self {
        Self(envelope)
    }
}

#[derive(Message)]
pub(crate) struct WorkerResult {
    pub(crate) tick: u64,
    pub(crate) result: ExchangeResult,
}

#[derive(Message, Clone, Copy)]
pub(crate) struct LaneSample {
    pub(crate) tick: u64,
    pub(crate) x_mm: i32,
    pub(crate) contacts: u32,
    pub(crate) began: bool,
    pub(crate) ended: bool,
    pub(crate) overlapping: bool,
}

/// Retirement cause supplied by the reviewed authority/transport observer.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum PeerRetirementReason {
    Clean,
    Timeout,
    Replacement,
    Unknown,
}

#[derive(Clone, Copy)]
pub(crate) struct PeerRetirement {
    pub(crate) tick: u64,
    pub(crate) peer: Entity,
    pub(crate) epoch: u64,
    pub(crate) player: u64,
    pub(crate) reason: PeerRetirementReason,
    pub(crate) timeout_seconds: u32,
    pub(crate) idle_milliseconds: Option<u64>,
}

impl PeerRetirement {
    fn observation(self, timing: Option<RetirementTiming>) -> Observation {
        Observation::RetiredPeer {
            tick: self.tick,
            peer: self.peer.to_bits(),
            epoch: self.epoch,
            player: self.player,
            reason: self.reason,
            timeout_seconds: self.timeout_seconds,
            idle_milliseconds: self.idle_milliseconds,
            timing,
        }
    }
}

/// Public observation of the authority's actual protocol refusal.
#[derive(Clone)]
pub(crate) struct ProtocolRefusal {
    tick: u64,
    evidence_id: Box<str>,
    expected_project_sha256: [u8; 32],
    observed_project_sha256: [u8; 32],
}

#[derive(Clone, Copy)]
pub(in crate::server) struct AcknowledgedContact {
    pub(in crate::server) body_id: u64,
    pub(in crate::server) begin_tick: u64,
    pub(in crate::server) cue_id: u64,
}

#[derive(Clone, Copy)]
pub(in crate::server) enum ReplyContact {
    None,
    Acknowledged(Option<AcknowledgedContact>),
}

/// Public observation of a successfully validated response.
#[derive(Clone, Copy)]
pub(crate) struct ValidatedWorkerReply {
    tick: u64,
    request_id: u64,
    incarnation: u64,
    direction: Direction,
    acknowledgement: ReplyContact,
}

/// Observer-only data for the closed five-action gameplay trial.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct GameplayTrialFact {
    pub leg: TrialLeg,
    pub stamp: Option<TrialApplicationStamp>,
    pub observation: TrialObservation,
}

/// Host application observation order, independent of the native writer.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialApplicationStamp {
    pub order: std::num::NonZeroU64,
    pub tick: u64,
}

/// The observed immutable carrier pair, with independent formation and append identifiers.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialSourcePair {
    pub formation: std::num::NonZeroU64,
    pub occurrence: std::num::NonZeroU64,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) enum TrialLeg {
    Impaired,
    Zero,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
#[repr(u8)]
pub(crate) enum TrialEvent {
    E0 = 0,
    E1 = 1,
    E2 = 2,
    E3 = 3,
    E4 = 4,
}

/// Identity and actual action of a paired ordinary input, as observed by the producer.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialInput {
    pub event: TrialEvent,
    pub pair: TrialSourcePair,
    pub peer: Entity,
    pub player: u64,
    pub epoch: u64,
    pub input_sequence: u64,
    pub target_tick: u64,
    pub action: networking::Action,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialSource {
    pub input: TrialInput,
    pub original_arrival_ordinal: u64,
    pub available_tick: u64,
    pub source_tick: u64,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
#[repr(u8)]
pub(crate) enum TrialCopy {
    Original = 0,
    AuthoredCopy = 1,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialRelease {
    pub source: TrialSource,
    pub release_ordinal: u8,
    pub copy: TrialCopy,
    pub planned_release_tick: u64,
    pub actual_release_tick: u64,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
enum TrialArrivalKind {
    Original,
    Retry,
}

/// Actual raw payload identity and optional ordinary context, independent of the SH20 bundle.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialRawInput {
    pub peer: Option<Entity>,
    pub player: Option<u64>,
    pub epoch: u64,
    pub input_sequence: u64,
    pub target_tick: u64,
    pub action: networking::Action,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialRawProvenance {
    event: TrialEvent,
    kind: TrialArrivalKind,
    pair: TrialSourcePair,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl TrialRawProvenance {
    pub(crate) fn from_shared(provenance: crate::shared::trial::SourceProvenance) -> Option<Self> {
        use crate::shared::trial::AppendKind;

        let event = match provenance.event {
            0 => TrialEvent::E0,
            1 => TrialEvent::E1,
            2 => TrialEvent::E2,
            3 => TrialEvent::E3,
            4 => TrialEvent::E4,
            _ => return None,
        };
        let kind = match provenance.kind {
            AppendKind::Original => TrialArrivalKind::Original,
            AppendKind::Retry => TrialArrivalKind::Retry,
        };
        Some(Self {
            event,
            kind,
            pair: TrialSourcePair {
                formation: provenance.pair.formation.as_nonzero(),
                occurrence: provenance.pair.occurrence.as_nonzero(),
            },
        })
    }
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) enum TrialDecision {
    Retained {
        original: TrialPlannedRelease,
        copy: Option<TrialPlannedRelease>,
    },
    Dropped,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialPlannedRelease {
    pub ordinal: u8,
    pub tick: u64,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) enum TrialDisposition {
    ExcludedRetry,
    Selected,
    Coalesced,
    Refused,
    Cancelled,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) enum TrialObservation {
    RawArrival {
        arrival_ordinal: std::num::NonZeroU64,
        arrival_tick: u64,
        observed: TrialRawInput,
        provenance: Option<TrialRawProvenance>,
    },
    SourceSlot(TrialSource),
    CancelledUnreleased {
        input: TrialInput,
        original_arrival_ordinal: u64,
    },
    RetryDisposition {
        input: TrialInput,
        arrival_ordinal: u64,
        original_arrival_ordinal: u64,
        disposition_tick: u64,
        disposition: TrialDisposition,
    },
    Decision {
        source: TrialSource,
        decision_tick: u64,
        decision: TrialDecision,
    },
    ScheduledRelease(TrialRelease),
    Queued {
        release: TrialRelease,
        queue_tick: u64,
        last_collected_tick: u64,
    },

    QueueDisposition {
        release: TrialRelease,
        disposition_tick: u64,
        disposition: TrialDisposition,
    },
}

/// Actual typed input as seen by the ordinary Collect callback.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialCollectedInput {
    pub peer: Entity,
    pub epoch: u64,
    pub input_sequence: u64,
    pub target_tick: u64,
    pub collected_tick: u64,
    pub source: Option<CollectedInput>,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl TrialCollectedInput {
    fn matching_source(self) -> Option<CollectedInput> {
        self.source.filter(|source| {
            source.peer == self.peer
                && source.epoch == self.epoch
                && source.input_sequence == self.input_sequence
                && source.target_tick == self.target_tick
                && source.collected_tick == self.collected_tick
        })
    }
}

/// Provenance captured by the selected application producer at Collect.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) enum TrialCallbackProvenance {
    Release(TrialRelease),
    Unavailable,
}

/// The preceding actual Collect in this leg, in application observation order.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) enum TrialPriorCallback {
    NoneObserved,
    Observed(std::num::NonZeroU64),
    Unavailable,
}

/// One actual callback, even when its provenance could not be observed.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
#[derive(Clone, Copy)]
pub(crate) struct TrialCollection {
    leg: TrialLeg,
    stamp: Option<TrialApplicationStamp>,
    provenance: TrialCallbackProvenance,
    prior_callback: TrialPriorCallback,
    observed: TrialCollectedInput,
}

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
impl TrialCollection {
    /// Supply QA34's checked current order, independent of the preceding callback.
    pub(crate) fn observed(
        leg: TrialLeg,
        current_order: Option<std::num::NonZeroU64>,
        prior_callback: TrialPriorCallback,
        provenance: TrialCallbackProvenance,
        observed: TrialCollectedInput,
    ) -> Self {
        Self {
            leg,
            stamp: current_order.map(|order| TrialApplicationStamp {
                order,
                tick: observed.collected_tick,
            }),
            provenance,
            prior_callback,
            observed,
        }
    }
}

/// Immutable ordinary gameplay input observed at the original Collect boundary.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct CollectedInput {
    pub collect_ordinal: u64,
    pub peer: Entity,
    pub player: u64,
    pub epoch: u64,
    pub input_sequence: u64,
    pub target_tick: u64,
    pub collected_tick: u64,
    pub action: networking::Action,
}

#[derive(Clone, Copy)]
pub(crate) struct TakeApplied {
    pub source: CollectedInput,
    pub tick: u64,
    pub before_owner: Option<u64>,
    pub after_owner: Option<u64>,
    pub before_revision: u64,
    pub after_revision: u64,
}

/// Host facts from the reviewed authority adapter and ordinary game presentation.
#[derive(Message)]
pub(crate) enum AuthorityFact {
    GamePlayerSlot {
        peer: Entity,
        remote_id: u64,
        player: u64,
        epoch: u64,
        slot: u64,
        tick: u64,
    },
    ViewerDisplay {
        player: u64,
        anchor_tick: u64,
        step: &'static str,
        target_tick: u64,
        tick: u64,
        applied: bool,
    },
    Snapshot(networking::ConfirmedState),
    ProtocolRefused(ProtocolRefusal),
    ValidatedWorkerReply(ValidatedWorkerReply),
    OwnershipApplied(TakeApplied),
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    GameplayTrial(GameplayTrialFact),
    /// Use instead of the standalone host fact for this same callback.
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    GameplayTrialCollected(TrialCollection),
    /// One occurrence handled by the ordinary gameplay Collect callback.
    HostInputCollected {
        peer: Entity,
        epoch: u64,
        input_sequence: u64,
        target_tick: u64,
        collected_tick: u64,
        source: Option<CollectedInput>,
    },
    AdmittedPeer {
        peer: Entity,
        epoch: u64,
        player: u64,
    },
    RetiredPeer {
        tick: u64,
        peer: Entity,
        epoch: u64,
        player: u64,
        reason: PeerRetirementReason,
        timeout_seconds: u32,
        idle_milliseconds: Option<u64>,
    },
    PeerActivated {
        peer: Entity,
        epoch: u64,
        player: u64,
        tick: u64,
        observed_at: Instant,
    },
    PeerRetiredObserved {
        retirement: PeerRetirement,
        observed_at: Instant,
        old_expiry: Option<Instant>,
    },
    NativePeerActivated {
        peer: Entity,
        epoch: u64,
        player: u64,
        tick: u64,
        observed_at: Instant,
        reading: NativeReading,
        retirement: Option<NativeJoin>,
    },
    NativePeerRetired {
        retirement: PeerRetirement,
        observed_at: Instant,
        old_expiry: Option<Instant>,
        reading: NativeReading,
        join: NativeJoin,
    },
    CommittedCue {
        tick: u64,
        id: u64,
    },
}

impl AuthorityFact {
    pub(in crate::server) fn with_native_activation(
        self,
        reading: Option<NativeReading>,
        retirement: Option<NativeJoin>,
    ) -> Self {
        match (self, reading) {
            (
                Self::PeerActivated {
                    peer,
                    epoch,
                    player,
                    tick,
                    observed_at,
                },
                Some(reading),
            ) if retirement.is_none_or(|join| {
                join.new_peer == peer.to_bits() && join.new_epoch == epoch && join.player == player
            }) =>
            {
                Self::NativePeerActivated {
                    peer,
                    epoch,
                    player,
                    tick,
                    observed_at,
                    reading,
                    retirement,
                }
            }
            (fact, _) => fact,
        }
    }
    pub(in crate::server) fn with_native_retirement(
        self,
        native: Option<(NativeReading, NativeJoin)>,
    ) -> Self {
        match (self, native) {
            (
                Self::PeerRetiredObserved {
                    retirement,
                    observed_at,
                    old_expiry,
                },
                Some((reading, join)),
            ) if retirement.reason == PeerRetirementReason::Replacement
                && join.old_peer == retirement.peer.to_bits()
                && join.old_epoch == retirement.epoch
                && join.player == retirement.player =>
            {
                Self::NativePeerRetired {
                    retirement,
                    observed_at,
                    old_expiry,
                    reading,
                    join,
                }
            }
            (fact, _) => fact,
        }
    }
    /// Describe the actual successful decision and any consumed contact.
    pub(in crate::server) fn validated_worker_reply(
        tick: u64,
        request_id: u64,
        incarnation: u64,
        direction: Direction,
        acknowledgement: ReplyContact,
    ) -> Self {
        Self::ValidatedWorkerReply(ValidatedWorkerReply {
            tick,
            request_id,
            incarnation,
            direction,
            acknowledgement,
        })
    }

    /// Record the observed tick and the public ID bound by the refusal producer.
    pub(crate) fn protocol_refused(
        tick: u64,
        evidence_id: &str,
        expected_project_sha256: [u8; 32],
        observed_project_sha256: [u8; 32],
    ) -> Option<Self> {
        // Match the public receipt's ASCII evidence ID grammar.
        let [first, rest @ ..] = evidence_id.as_bytes() else {
            return None;
        };
        if evidence_id.len() > 96
            || !first.is_ascii_alphanumeric()
            || !rest
                .iter()
                .all(|byte| byte.is_ascii_alphanumeric() || matches!(*byte, b'_' | b'-'))
        {
            return None;
        }
        Some(Self::ProtocolRefused(ProtocolRefusal {
            tick,
            evidence_id: evidence_id.into(),
            expected_project_sha256,
            observed_project_sha256,
        }))
    }

    /// Use the host instant observed at activation and emit one fact per transition.
    pub(crate) fn peer_activated(
        peer: Entity,
        epoch: u64,
        player: u64,
        tick: u64,
        observed_at: Instant,
    ) -> Self {
        Self::PeerActivated {
            peer,
            epoch,
            player,
            tick,
            observed_at,
        }
    }

    /// Supply the old attempt's actual deadline on the same host clock, if observed.
    pub(crate) fn peer_retired(
        retirement: PeerRetirement,
        observed_at: Instant,
        old_expiry: Option<Instant>,
    ) -> Self {
        Self::PeerRetiredObserved {
            retirement,
            observed_at,
            old_expiry,
        }
    }
}

#[derive(Message)]
pub(crate) enum Publication {
    State(PublishState),
    Cue(PublishCue),
    Outcome(PublishOutcome),
}

#[derive(Message)]
pub(crate) struct WorkerLifecycle(pub(crate) Telemetry);

#[derive(Resource)]
pub(crate) struct WorkerStatus {
    pub(crate) instance: u64,
    pub(crate) incarnation: Option<u64>,
    pub(crate) pid: Option<u32>,
    pub(crate) dropped_telemetry: u64,
}

#[derive(SystemSet, Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub(crate) struct Exchange;

#[derive(Resource)]
struct Boot {
    endpoint: Entity,
    deadline: Instant,
    online: bool,
}

#[derive(Resource, Default)]
struct ExchangeDeadline(Option<Instant>);

const WORKER_LIFECYCLE_BATCH: usize = 32;
const DEFERRED_LIFECYCLE_LIMIT: usize =
    WORKER_LIFECYCLE_BATCH * super::simulation::MAX_TICKS_PER_UPDATE as usize;

#[derive(Resource, Default)]
struct WorkerJournal {
    ready: Option<(u64, u32)>,
    deferred: VecDeque<Telemetry>,
}

impl WorkerJournal {
    fn record_lifecycle(&mut self, event: Telemetry, record: &mut impl FnMut(Observation)) {
        if let Telemetry::Ready { incarnation, pid, .. } = event {
            self.ready = Some((incarnation, pid));
        }
        record(lifecycle_observation(event));
    }

    fn next_lifecycle(
        &mut self,
        poll: impl FnOnce() -> Option<Telemetry>,
        mut record: impl FnMut(Observation),
    ) -> Option<Telemetry> {
        if let Some(event) = self.deferred.pop_front() {
            return Some(event);
        }
        let event = poll()?;
        self.record_lifecycle(event, &mut record);
        Some(event)
    }

    fn record_exchange(
        &mut self,
        exchange: Observation,
        mut poll: impl FnMut() -> Option<Telemetry>,
        mut record: impl FnMut(Observation),
    ) {
        if let Observation::Worker {
            outcome: "reply",
            returned_incarnation: Some(incarnation),
            worker_pid: Some(pid),
            ..
        } = &exchange
        {
            let identity = Some((*incarnation, *pid));
            // Ready is sent before this incarnation serves requests. Preserve
            // that order in the journal, but deliver lifecycle messages in PreUpdate.
            for _ in 0..WORKER_LIFECYCLE_BATCH {
                if self.ready == identity || self.deferred.len() >= DEFERRED_LIFECYCLE_LIMIT {
                    break;
                }
                let Some(event) = poll() else {
                    break;
                };
                self.record_lifecycle(event, &mut record);
                self.deferred.push_back(event);
            }
        }
        record(exchange);
    }
}

#[cfg(test)]
include!("cases/worker_ready_precedes_reply_between_lifecycle_drains.rs");

/// Inserted by the reviewed installer only after admission, prepared exchanges,
/// reply acceptance and filtered publication are all wired.
#[derive(Resource)]
pub(in crate::server) struct ReviewedAuthorityEdges;

pub(super) fn require_reviewed_edges(app: &App) -> Result<(), String> {
    if !app.world().contains_resource::<ReviewedAuthorityEdges>() {
        return Err(
            "live authority admission, reply and publication adapters are not installed".into(),
        );
    }
    Ok(())
}

// L146 extra private reservation. No ambient selector or generic flag.
#[cfg(all(windows,target_arch="x86_64",debug_assertions,not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
#[derive(Resource)]
pub(crate) struct DeadlineCaptureAdmission {
    pub(crate) capture: CaptureIdentity,
    pub(crate) selection: worker::DeadlineSelection,
    pub(crate) owned_root: std::path::PathBuf,
    pub(crate) host_trace: std::path::PathBuf,
}
#[cfg(all(windows,target_arch="x86_64",debug_assertions,not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
#[derive(Resource)]
struct AcceptedDeadlineRecorder {
    capture:CaptureIdentity,
    trace:std::path::PathBuf,
}
#[cfg(all(windows,target_arch="x86_64",debug_assertions,not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
pub(crate) fn install_deadline_capture(app:&mut App,admitted:DeadlineCaptureAdmission)->Result<(),String> {
    if app.world().contains_resource::<observations::DeadlineCaptureClaim>() {
        return Err("repeated deadline capture selection".into());
    }
    let mut selection=admitted.selection;
    selection.validate_intent().map_err(|_|"invalid admitted deadline intent")?;
    let accepted=app.world().get_resource::<AcceptedDeadlineRecorder>()
        .ok_or("actual Host recorder is unavailable")?;
    let actual=app.world().get_resource::<Sink>().ok_or("actual Host authority Sink unavailable")?
        .deadline_capture_identity();
    let same_authority=|a:CaptureIdentity,b:CaptureIdentity| a.run_id==b.run_id &&
        a.session_id==b.session_id && a.process==b.process &&
        matches!((a.role,b.role),(Role::Authority,Role::Authority));
    if !same_authority(actual,admitted.capture) || !same_authority(actual,accepted.capture) {
        return Err("deadline admission differs from actual installed capture tuple".into());
    }
    if std::fs::canonicalize(&admitted.host_trace).map_err(|_|"admitted Host trace unavailable")? !=
        std::fs::canonicalize(&accepted.trace).map_err(|_|"accepted Host trace unavailable")? {
        return Err("deadline admission differs from accepted recorder trace".into());
    }
    if !matches!(admitted.capture.role,Role::Authority) || admitted.capture.process==0 || admitted.capture.process>i64::MAX as u64 ||
        admitted.capture.run_id!=selection.run || admitted.capture.session_id!=selection.session ||
        selection.host_pid!=0 || selection.host_birth!=0 ||
        !admitted.owned_root.is_absolute() || !admitted.host_trace.is_absolute()
    {return Err("deadline capture original association differs".into());}
    let root=std::fs::canonicalize(&admitted.owned_root).map_err(|_|"deadline owned root unavailable")?;
    let parent=admitted.host_trace.parent().ok_or("deadline Host trace has no parent")?;
    if std::fs::canonicalize(parent).map_err(|_|"deadline Host trace root unavailable")?!=root {
        return Err("deadline sidecar outside original owned root".into());
    }
    for ancestor in admitted.owned_root.ancestors() {
        use std::os::windows::fs::MetadataExt;
        let metadata=std::fs::symlink_metadata(ancestor).map_err(|_|"deadline root ancestor unavailable")?;
        if metadata.file_attributes() & 0x400 != 0 {return Err("linked deadline root ancestor".into());}
    }
    let leaf=admitted.host_trace.file_name().and_then(|v|v.to_str()).ok_or("invalid deadline trace leaf")?;
    let output=root.join(format!("{leaf}.ws310.jsonl"));
    let stages_output=root.join(format!("{leaf}.protocol-native-stages.jsonl"));
    {use std::os::windows::ffi::OsStrExt;
        if [&output,&stages_output].iter().any(|p|p.as_os_str().encode_wide().count()+1>260) {
            return Err("Protocol diagnostic sidecar exceeds260 UTF-16 units including terminator".into());
        }
    }
    if output.try_exists().map_err(|_|"deadline freshness unknown")? {return Err("deadline sidecar already exists".into());}
    if stages_output.try_exists().map_err(|_|"native stage freshness unknown")? {return Err("native stage sidecar already exists".into());}
    let (pid,birth)=observations::deadline_host_identity().map_err(|_|"actual deadline Host identity unavailable")?;
    selection.host_pid=pid;
    selection.host_birth=birth;
    let stages=observations::NativeProtocolStageCapture::start(&stages_output,actual,pid,birth)
        .map_err(|_|"native Protocol stage writer unavailable")?;
    app.world_mut().resource_mut::<Sink>().arm_protocol_queue()
        .map_err(|_|"selected Protocol capture queue could not be armed")?;
    if !app.world().resource::<super::authority::issuer::IssuedAttempts>().enable_delivery() {
        return Err("selected native Protocol delivery adapter already enabled".into());
    }
    app.insert_resource(stages);
    app.insert_resource(observations::DeadlineCaptureSelection {selection,output});
    app.insert_resource(observations::DeadlineCaptureClaim);
    Ok(())
}

pub(super) fn install(
    app: &mut App,
    config: &ServerConfig,
    module: Module,
    credentials: &ServerCredentials,
) -> Result<(), String> {
    if credentials.endpoint() != config.bind {
        return Err("host bind does not match the provisioned session endpoint".into());
    }
    install_recorder(app)?;
    #[cfg(all(windows,target_arch="x86_64",debug_assertions,not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
    if let Some(selected)=app.world_mut().remove_resource::<DeadlineCaptureAdmission>() {
        install_deadline_capture(app,selected)?;
    }
    #[cfg(all(target_os = "windows", debug_assertions))]
    ordinary_full::HostDisplay::arm_selected(app.world_mut())?;
    let instance = 1;
    let worker = Worker::start(
        module,
        WorkerConfig {
            executable: None,
            expected_build: expected_worker_build()?,
            instance,
            fuel: MOVEMENT_FUEL,
            epochs: MOVEMENT_EPOCHS,
            startup_timeout: STARTUP_TIMEOUT,
        },
    )
    .map_err(|error| format!("could not start the live worker: {error}"))?;

    #[cfg(all(windows,target_arch="x86_64",debug_assertions,not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
    if let Some(selected)=app.world_mut().remove_resource::<observations::DeadlineCaptureSelection>() {
        let (trace,receiver)=worker::DeadlineTrace::channel(selected.selection)
            .map_err(|error|format!("invalid deadline capture: {error}"))?;
        let sidecar=observations::DeadlineSidecar::start(&selected.output,std::sync::Arc::clone(&trace),receiver)
            .map_err(|error|format!("could not open deadline sidecar: {error}"))?;
        worker.select_deadline_trace(trace).map_err(|error|format!("could not select deadline capture: {error}"))?;
        app.insert_resource(sidecar);
    }

    let endpoint = networking::start_server(
        app,
        config.bind,
        NetcodeServer::new(NetcodeConfig {
            protocol_id: PROTOCOL_ID,
            private_key: credentials.private_key(),
            client_timeout_secs: CONNECTION_TIMEOUT_SECONDS,
            ..Default::default()
        }),
    );
    #[cfg(debug_assertions)]
    app.add_message::<QualifyOwnedWorkerLoss>();
    app.insert_resource(worker)
        .insert_resource(Boot {
            endpoint,
            deadline: Instant::now() + STARTUP_TIMEOUT,
            online: false,
        })
        .insert_resource(WorkerStatus {
            instance,
            incarnation: None,
            pid: None,
            dropped_telemetry: 0,
        })
        .init_resource::<ExchangeDeadline>()
        .init_resource::<WorkerJournal>()
        .init_resource::<FactJournal>()
        .add_message::<PreparedExchange>()
        .add_message::<WorkerResult>()
        .add_message::<WorkerLifecycle>()
        .add_message::<LaneSample>()
        .add_message::<Publication>()
        .add_message::<AuthorityFact>()
        .add_systems(
            FixedPostUpdate,
            capture_tick.after(super::simulation::RecordTick),
        )
        .configure_sets(
            FixedUpdate,
            Exchange.after(Phase::Prepare).before(Phase::Decide),
        )
        .add_systems(PreUpdate, (check_boot, drain_worker_lifecycle))
        .add_systems(OnEnter(SessionState::Open), report_online)
        .add_systems(
            Last,
            record_closed_facts.run_if(not(in_state(SessionState::Open))),
        )
        .add_systems(
            FixedUpdate,
            (
                worker_status.before(Phase::Collect),
                set_deadline.after(Phase::Collect).before(Phase::Prepare),
                exchange.in_set(Exchange),
                sample_lane.in_set(Phase::Finish),
                publish.after(Phase::Publish),
            ),
        )
        .set_runner(run_and_finish_capture);
    if app.world().contains_resource::<super::sessions::profiles::RequestedProfiles>() {
        super::sessions::profiles::install(app);
    }
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    app.add_systems(
        FixedPostUpdate,
        gameplay::record_terminal.after(capture_tick),
    );
    Ok(())
}

fn expected_worker_build() -> Result<Option<[u8; 32]>, String> {
    let Some(value) = env::var_os("WRECKSHOP_LIVE_WORKER_SHA256") else {
        return Ok(None);
    };
    let text = value.to_str().ok_or("invalid live worker SHA-256")?;
    if text.len() != 64 || !text.bytes().all(|byte| byte.is_ascii_hexdigit()) {
        return Err("invalid live worker SHA-256".into());
    }
    let mut digest = [0; 32];
    for (index, byte) in digest.iter_mut().enumerate() {
        *byte = u8::from_str_radix(&text[index * 2..index * 2 + 2], 16)
            .map_err(|_| "invalid live worker SHA-256")?;
    }
    Ok(Some(digest))
}

fn install_recorder(app: &mut App) -> Result<(), String> {
    let Some(path) = env::var_os("WRECKSHOP_LIVE_TRACE") else {
        return Ok(());
    };
    fn id(name: &str) -> Result<u64, String> {
        env::var(name)
            .ok()
            .and_then(|value| value.parse().ok())
            .filter(|value| *value != 0)
            .ok_or_else(|| format!("missing or invalid recorder ID {name}"))
    }
    let identity = CaptureIdentity {
        run_id: id("WRECKSHOP_LIVE_RUN_ID")?,
        session_id: id("WRECKSHOP_LIVE_SESSION_ID")?,
        process: id("WRECKSHOP_LIVE_PROCESS_ID")?,
        role: Role::Authority,
    };
    let mut sidecar = path.clone();
    sidecar.push(".authority.jsonl");
    let timing_enabled =
        env::var_os("WRECKSHOP_LIVE_UPDATE_TIMING").as_deref() == Some(std::ffi::OsStr::new("1"));
    let timing_path = timing_enabled.then(|| {
        let mut timing_path = path.clone();
        timing_path.push(".updates.jsonl");
        PathBuf::from(timing_path)
    });
    let accepted_trace=PathBuf::from(path);
    let recorder = Recorder::open(&accepted_trace, identity)
        .map_err(|error| format!("could not open authority timing capture: {error}"))?;
    let sink = Sink::open(&PathBuf::from(sidecar), identity, timing_path.as_deref())
        .map_err(|error| format!("could not open authority gameplay capture: {error}"))?;
    #[cfg(all(windows,target_arch="x86_64",debug_assertions,not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
    if app.world().contains_resource::<DeadlineCaptureAdmission>() {
        app.insert_resource(AcceptedDeadlineRecorder {capture:identity,trace:accepted_trace});
    }
    app.insert_resource(recorder)
        .insert_resource(sink)
        .add_observer(observe_replacement_transport_close);
    #[cfg(all(windows, debug_assertions))]
    if let Some(hz) = crate::shared::diagnostics::windows_qpc_frequency() {
        app.insert_resource(super::simulation::PreApplyClock(hz));
    }
    if timing_enabled {
        timing::install(app);
    }
    Ok(())
}

// One designated occurrence per supervised authority capture, before app.run().
#[cfg(all(
    target_os = "windows",
    debug_assertions,
    not(feature = "gameplay-trial")
))]
#[derive(Resource)]
struct H11Fence(std::num::NonZeroU32);

#[cfg(all(
    target_os = "windows",
    debug_assertions,
    not(feature = "gameplay-trial")
))]
pub(super) fn arm_h11(
    app: &mut App,
    expected: CaptureIdentity,
    open_seconds: std::num::NonZeroU32,
) -> Result<(), String> {
    let world = app.world();
    let sink = world
        .get_resource::<Sink>()
        .ok_or("H11 requires an authority capture")?;
    let actual = sink.identity();
    if !matches!(expected.role, Role::Authority)
        || !matches!(actual.role, Role::Authority)
        || actual.run_id != expected.run_id
        || actual.session_id != expected.session_id
        || actual.process != expected.process
        || !world.contains_resource::<Recorder>()
        || !sink.updates_enabled()
    {
        return Err("H11 requires the designated tick and update capture".into());
    }
    if world.contains_resource::<H11Fence>() {
        return Err("duplicate H11 designation".into());
    }
    app.insert_resource(H11Fence(open_seconds));
    Ok(())
}

fn run_and_finish_capture(mut app: App) -> AppExit {
    use bevy::app::PluginsState;
    while app.plugins_state() == PluginsState::Adding {
        bevy::tasks::tick_global_task_pools_on_main_thread();
        std::thread::yield_now();
    }
    app.finish();
    app.cleanup();
    let mut timing = app
        .world()
        .get_resource::<Sink>()
        .is_some_and(Sink::updates_enabled)
        .then(timing::Run::default);
    #[cfg(all(
        target_os = "windows",
        debug_assertions,
        not(feature = "gameplay-trial")
    ))]
    if let Some(H11Fence(seconds)) = app.world_mut().remove_resource::<H11Fence>() {
        timing = Some(timing::Run::h11(seconds.get()));
    }
    #[cfg(all(target_os = "windows", debug_assertions))]
    let mut full = app
        .world_mut()
        .remove_non_send::<ordinary_full::HostDisplay>();
    let exit = loop {
        let start = Instant::now();
        if let Some(timing) = timing.as_mut() {
            timing.begin(&mut app, start);
        }
        app.update();
        let update_end = timing.as_mut().map(|timing| {
            let end = Instant::now();
            timing.observe_return(app.world());
            end
        });
        let exit = app.should_exit();
        #[cfg(all(target_os = "windows", debug_assertions))]
        if exit.is_none()
            && let Some(full) = full.as_mut()
        {
            full.between_updates(app.world_mut());
        }
        let mut sleep = None;
        if exit.is_none()
            && let Some(wait) = PACE.checked_sub(start.elapsed())
        {
            let sleep_start = timing.as_ref().map(|_| Instant::now());
            std::thread::sleep(wait);
            sleep = sleep_start.map(|start| (wait, start.elapsed()));
        }
        if let (Some(timing), Some(update_end)) = (timing.as_ref(), update_end) {
            timing.finish(&mut app, update_end, sleep);
        }
        if let Some(exit) = exit {
            break exit;
        }
    };
    let deadline = Instant::now() + HOST_STOP_WAIT;
    let session_closed =
        *app.world().resource::<State<SessionState>>().get() == SessionState::Closed;
    let endpoint_stopped = app
        .world()
        .get_resource::<Boot>()
        .map(|boot| app.world().get::<Stopped>(boot.endpoint).is_some());
    let tick = app.world().resource::<Tick>().committed();
    let debt = app.world().resource::<Tick>().outstanding();
    let has_worker = app.world().contains_resource::<Worker>();
    let worker_at_exit = poll_before(deadline, &mut Instant::now, || {
        app.world()
            .get_resource::<Worker>()
            .and_then(Worker::shutdown_complete)
    });
    let restoration_at_exit = poll_before(deadline, &mut Instant::now, || {
        poll_restoration_stop(app.world_mut())
    });
    if worker_at_exit == CleanupStatus::Pending
        && Instant::now() < deadline
        && let Some(worker) = app.world().get_resource::<Worker>()
    {
        worker.request_shutdown();
    }
    let (worker_cleanup, restoration_cleanup) = finish_worker_shutdown(
        deadline,
        has_worker,
        worker_at_exit,
        restoration_at_exit,
        Instant::now,
        std::thread::sleep,
        |restoration| {
            if restoration {
                poll_restoration_stop(app.world_mut())
            } else {
                app.world()
                    .get_resource::<Worker>()
                    .and_then(Worker::shutdown_complete)
            }
        },
    );
    if matches!(worker_cleanup, CleanupStatus::Late(_)) {
        eprintln!("host worker shutdown observed only after cleanup deadline: {worker_cleanup:?}");
    }
    if restoration_at_exit != CleanupStatus::InTime(true) {
        eprintln!(
            "host worker restoration was not clean at app exit: {restoration_at_exit:?}; cleanup: {restoration_cleanup:?}"
        );
    }
    let worker_at_app_exit = worker_at_exit.in_time();
    let worker_shutdown = worker_cleanup.in_time();
    let mut worker = app.world_mut().remove_resource::<Worker>();
    let worker_drops = worker.as_ref().map_or(0, Worker::dropped_telemetry);
    let stop_complete = exit.is_success()
        && session_closed
        && debt == 0
        && endpoint_stopped == Some(true)
        && worker_at_app_exit == Some(true)
        && restoration_at_exit == CleanupStatus::InTime(true);
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    let trial_terminal = gameplay::terminal_at_exit(app.world_mut(), tick);
    let gameplay = app.world_mut().remove_resource::<Sink>().map(|mut sink| {
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        if let Some(row) = trial_terminal {
            sink.record(row);
        }
        if let Some(worker) = worker.as_mut() {
            while let Some(event) = worker.poll_telemetry() {
                sink.record(lifecycle_observation(event));
            }
            #[cfg(debug_assertions)]
            while let Some(event) = worker.poll_qualification() {
                sink.record(Observation::WorkerQualification(event));
            }
        }
        sink.record(Observation::HostStop {
            tick,
            debt,
            app_exit_code: match exit {
                AppExit::Success => 0,
                AppExit::Error(code) => code.get(),
            },
            session_closed,
            endpoint_stopped,
            worker_at_app_exit,
            worker_shutdown,
        });
        sink.finish(worker_drops, stop_complete)
    });
    let timing = app
        .world_mut()
        .remove_resource::<Recorder>()
        .map(Recorder::finish);
    for error in [gameplay, timing]
        .into_iter()
        .flatten()
        .filter_map(Result::err)
    {
        eprintln!("authority capture shutdown failed: {error}");
        return AppExit::error();
    }
    #[cfg(all(target_os = "windows", debug_assertions))]
    if let Some(full) = full
        && let Err(error) = full.finish()
    {
        eprintln!("ordinary Full application evidence unavailable: {error}");
    }
    if exit.is_success() && !stop_complete {
        eprintln!("host exited without a complete operator stop");
        return AppExit::error();
    }
    exit
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum CleanupStatus {
    Pending,
    InTime(bool),
    Late(bool),
}

impl CleanupStatus {
    fn in_time(self) -> Option<bool> {
        match self {
            Self::InTime(clean) => Some(clean),
            Self::Pending | Self::Late(_) => None,
        }
    }
}

fn poll_before(
    deadline: Instant,
    now: &mut impl FnMut() -> Instant,
    poll: impl FnOnce() -> Option<bool>,
) -> CleanupStatus {
    if now() >= deadline {
        return CleanupStatus::Pending;
    }
    match poll() {
        Some(clean) if now() < deadline => CleanupStatus::InTime(clean),
        Some(clean) => CleanupStatus::Late(clean),
        None => CleanupStatus::Pending,
    }
}

fn finish_worker_shutdown(
    deadline: Instant,
    has_worker: bool,
    mut worker: CleanupStatus,
    mut restoration: CleanupStatus,
    mut now: impl FnMut() -> Instant,
    mut sleep: impl FnMut(Duration),
    mut poll: impl FnMut(bool) -> Option<bool>,
) -> (CleanupStatus, CleanupStatus) {
    while (has_worker && worker == CleanupStatus::Pending) || restoration == CleanupStatus::Pending
    {
        if now() >= deadline {
            break;
        }
        if has_worker && worker == CleanupStatus::Pending {
            worker = poll_before(deadline, &mut now, || poll(false));
        }
        if restoration == CleanupStatus::Pending {
            restoration = poll_before(deadline, &mut now, || poll(true));
        }
        if (!has_worker || worker != CleanupStatus::Pending)
            && restoration != CleanupStatus::Pending
        {
            break;
        }
        let remaining = deadline.saturating_duration_since(now());
        if remaining.is_zero() {
            break;
        }
        sleep(PACE.min(remaining));
    }
    (worker, restoration)
}

#[cfg(test)]
mod shutdown_tests {
    use super::*;
    use std::cell::Cell;

    include!("cases/cleanup_respects_single_deadline_and_keeps_late_results_separate.rs");
    include!("cases/worst_case_worker_stop_finishes_inside_the_host_wait.rs");
}

fn check_boot(
    mut boot: ResMut<Boot>,
    started: Query<(), With<Started>>,
    worker: Res<Worker>,
    mut next: ResMut<NextState<SessionState>>,
    mut exit: MessageWriter<AppExit>,
) {
    if boot.online {
        return;
    }
    let ready = started.contains(boot.endpoint) && worker.incarnation().is_some();
    if Instant::now() >= boot.deadline {
        eprintln!(
            "live host did not reach transport and worker readiness before its startup deadline"
        );
        exit.write(AppExit::error());
    } else if ready {
        boot.online = true;
        next.set(SessionState::Open);
    }
}

fn report_online() {
    println!("wreckshop server online");
}

fn drain_worker_lifecycle(
    mut worker: ResMut<Worker>,
    mut output: MessageWriter<WorkerLifecycle>,
    mut sink: Option<ResMut<Sink>>,
    mut journal: ResMut<WorkerJournal>,
) {
    for _ in 0..WORKER_LIFECYCLE_BATCH {
        let Some(event) = journal.next_lifecycle(
            || worker.poll_telemetry(),
            |observation| {
                if let Some(sink) = sink.as_deref_mut() {
                    sink.record(observation);
                }
            },
        ) else {
            break;
        };
        output.write(WorkerLifecycle(event));
    }
    #[cfg(debug_assertions)]
    for _ in 0..32 {
        let Some(event) = worker.poll_qualification() else {
            break;
        };
        if let Some(sink) = sink.as_deref_mut() {
            sink.record(Observation::WorkerQualification(event));
        }
    }
}

fn worker_status(worker: Res<Worker>, mut status: ResMut<WorkerStatus>) {
    let identity = worker.identity();
    status.incarnation = identity.map(|value| value.incarnation);
    status.pid = identity.map(|value| value.pid);
    status.dropped_telemetry = worker.dropped_telemetry();
}

fn worker_fault(failure: worker::Failure) -> WorkerFault {
    use worker::Failure;
    let kind = match failure {
        Failure::Launch(_) => "launch",
        Failure::Transport(_) => "transport",
        Failure::StartupTimeout => "startupTimeout",
        Failure::ShutdownTimeout => "shutdownTimeout",
        Failure::Exited(_) => "exited",
        Failure::Silent => "silent",
        Failure::Guest(_) => "guest",
    };
    let exit_code = match failure {
        Failure::Exited(code) => code,
        _ => None,
    };
    WorkerFault { kind, exit_code }
}

fn lifecycle_observation(event: Telemetry) -> Observation {
    match event {
        Telemetry::Ready {
            incarnation,
            pid,
            load_instance,
            loaded_digest,
            cold,
            recovery,
        } => Observation::WorkerReady {
            incarnation,
            pid,
            load_instance,
            loaded_digest,
            startup: cold,
            recovery,
        },
        Telemetry::Lost {
            incarnation,
            pid,
            reason,
        } => Observation::WorkerLost {
            incarnation,
            pid,
            failure: worker_fault(reason),
        },
        Telemetry::Shutdown { identity, result } => Observation::WorkerShutdown {
            incarnation: identity.incarnation,
            pid: identity.pid,
            failure: result.err().map(worker_fault),
        },
        Telemetry::Disabled => Observation::WorkerDisabled,
    }
}

fn set_deadline(mut deadline: ResMut<ExchangeDeadline>) {
    deadline.0 = Some(Instant::now() + REPLY_BUDGET);
}

fn exchange(
    tick: Res<Tick>,
    deadline: Res<ExchangeDeadline>,
    mut worker: ResMut<Worker>,
    mut prepared: MessageReader<PreparedExchange>,
    #[cfg(debug_assertions)] mut qualification: MessageReader<QualifyOwnedWorkerLoss>,
    mut completed: MessageWriter<WorkerResult>,
    recorder: Option<Res<Recorder>>,
    mut pending: ResMut<super::simulation::network_cost::PendingTicks>,
    mut sink: Option<ResMut<Sink>>,
    mut journal: ResMut<WorkerJournal>,
) {
    #[cfg(debug_assertions)]
    let qualification = {
        // Consume all messages for this step, including unmatched requests.
        let mut messages = qualification.read();
        let envelope = messages.next().map(|message| message.0);
        (messages.count() == 0).then_some(envelope).flatten()
    };
    let mut requests = prepared.read();
    let first = requests.next();
    let extra = requests.count();
    if let (Some(request), Some(deadline)) = (first, deadline.0)
        && extra == 0
        && request.envelope.tick == tick.current()
    {
        let run_exchange = Worker::exchange;
        #[cfg(debug_assertions)]
        let run_exchange = if qualification == Some(request.envelope) {
            Worker::exchange_with_owned_worker_loss
        } else {
            run_exchange
        };
        let result = run_exchange(&mut worker, request.envelope, request.record, deadline);
        if matches!(result.outcome, worker::Outcome::Reply(_))
            && let Some(recorder) = recorder.as_deref()
        {
            use crate::shared::diagnostics::{Link, LinkPhase, Sample};
            pending.hold(
                recorder.elapsed(),
                Sample::Link(Link {
                    phase: LinkPhase::WorkerReply,
                    epoch: None,
                    input_sequence: None,
                    request_id: Some(result.envelope.request),
                    tick: Some(tick.current()),
                    frame: None,
                }),
            );
        }
        if let Some(sink) = sink.as_deref_mut() {
            let outcome = match result.outcome {
                worker::Outcome::Reply(_) => "reply",
                worker::Outcome::Fault(_) => "fault",
                worker::Outcome::Expired => "expired",
                worker::Outcome::Busy => "busy",
                worker::Outcome::Unavailable => "unavailable",
            };
            let observation = Observation::Worker {
                tick: tick.current(),
                request_tick: request.envelope.tick,
                worker_pid: result.worker_pid,
                exchange_elapsed: result.elapsed,
                request_id: request.envelope.request,
                incarnation: request.envelope.incarnation,
                returned_request_id: (outcome == "reply").then_some(result.envelope.request),
                returned_incarnation: (outcome == "reply").then_some(result.envelope.incarnation),
                outcome,
                failure: match result.outcome {
                    worker::Outcome::Fault(failure) => Some(worker_fault(failure)),
                    _ => None,
                },
            };
            journal.record_exchange(
                observation,
                || worker.poll_telemetry(),
                |observation| sink.record(observation),
            );
        }
        completed.write(WorkerResult {
            tick: tick.current(),
            result,
        });
    }
}

fn sample_lane(
    tick: Res<Tick>,
    lane: Res<Lane>,
    mut contacts: Local<u32>,
    mut sample: MessageWriter<LaneSample>,
) {
    let contact = lane.contact();
    if contact.began {
        *contacts = contacts
            .checked_add(1)
            .expect("lane contact count overflow");
    }
    sample.write(LaneSample {
        tick: tick.current(),
        x_mm: lane.x_mm(),
        contacts: *contacts,
        began: contact.began,
        ended: contact.ended,
        overlapping: contact.overlapping,
    });
}

/// A one-shot journal association on the retiring native link itself.
#[derive(Component)]
struct PendingReplacementClose {
    attempt: u64,
    join: Option<NativeJoin>,
    sample: ReplacementTransportSample,
    initiated: bool,
}

#[derive(Clone, Copy)]
struct ReplacementTransportSample {
    endpoint: Entity,
    update: u64,
    native_seconds: u64,
}

impl ReplacementTransportSample {
    fn belongs_to(self, stamp: &lightyear::netcode::server_plugin::TimingStamp) -> bool {
        self.update == stamp.update && self.native_seconds == stamp.native_seconds.to_bits()
    }
}

pub(in crate::server) fn mark_replacement_transport(
    commands: &mut Commands,
    old: Entity,
    attempt: u64,
    join: NativeJoin,
) {
    commands.queue(move |world: &mut World| {
        if !world.contains_resource::<Sink>() {
            return;
        }
        let Some(endpoint) = world.get::<LinkOf>(old).map(|link| link.endpoint) else {
            return;
        };
        if world.get::<RemoteId>(old).map(|remote| remote.0) != Some(PeerId::Netcode(attempt)) {
            return;
        }
        let Some((_, stamp)) = world
            .get::<NetcodeServer>(endpoint)
            .and_then(|server| server.connection_timing(old))
        else {
            return;
        };
        let sample = ReplacementTransportSample {
            endpoint,
            update: stamp.update,
            native_seconds: stamp.native_seconds.to_bits(),
        };
        world.entity_mut(old).insert(PendingReplacementClose {
            attempt,
            join: Some(join),
            sample,
            initiated: false,
        });
    });
}

/// Queued immediately after this link's existing Disconnect. A native receive
/// update cannot run between the two readings of the same server cache.
pub(in crate::server) fn confirm_replacement_transport(commands: &mut Commands, old: Entity) {
    commands.queue(move |world: &mut World| {
        let Some(pending) = world.get::<PendingReplacementClose>(old) else {
            return;
        };
        let sample = pending.sample;
        let Some(server) = world.get::<NetcodeServer>(sample.endpoint) else {
            return;
        };
        if server
            .timeout_observations()
            .is_some_and(|batch| sample.belongs_to(batch.stamp))
            && server.connection_timing(old).is_none()
        {
            if let Some(mut pending) = world.get_mut::<PendingReplacementClose>(old) {
                pending.initiated = true;
            }
        }
    });
}

fn observe_replacement_transport_close(
    trigger: On<Add<Disconnected>>,
    mut links: Query<(&mut PendingReplacementClose, &RemoteId, &Disconnected), With<ClientOf>>,
    facts: Res<Messages<AuthorityFact>>,
    mut journal: ResMut<FactJournal>,
    mut sink: Option<ResMut<Sink>>,
) {
    let Some(sink) = sink.as_deref_mut() else {
        return;
    };
    let Ok((mut pending, remote, disconnected)) = links.get_mut(trigger.entity) else {
        return;
    };
    let Some(join) = pending.join.take() else {
        return;
    };
    if !pending.initiated
        || remote.0 != PeerId::Netcode(pending.attempt)
        || !matches!(&disconnected.reason, DisconnectedReason::ByPeer(None))
    {
        return;
    }

    // The successful replacement wrote its activation before the native close.
    journal.drain(sink, &facts);
    sink.record(Observation::ReplacementTransportClosed(join));
}

/// One cursor over authority facts, shared by the fixed step and the drain that
/// runs once the session stops stepping, so no fact is skipped or written twice.
#[derive(Resource, Default)]
struct FactJournal {
    cursor: MessageCursor<AuthorityFact>,
    native_refs: NativeRefs,
}

impl FactJournal {
    fn drain(&mut self, sink: &mut Sink, facts: &Messages<AuthorityFact>) {
        record_authority_facts(sink, self.cursor.read(facts), &mut self.native_refs);
    }
}

/// Retirement and late refusals are written after the last fixed step.
fn record_closed_facts(
    facts: Res<Messages<AuthorityFact>>,
    mut journal: ResMut<FactJournal>,
    mut sink: Option<ResMut<Sink>>,
) {
    if let Some(sink) = sink.as_deref_mut() {
        journal.drain(sink, &facts);
    }
}

#[cfg(test)]
include!("cases/facts_written_after_close_reach_the_journal_once.rs");

fn publish(
    mut messages: MessageReader<Publication>,
    authority: Res<Messages<AuthorityFact>>,
    mut journal: ResMut<FactJournal>,
    mut sink: Option<ResMut<Sink>>,
    mut states: MessageWriter<PublishState>,
    mut cues: MessageWriter<PublishCue>,
    mut outcomes: MessageWriter<PublishOutcome>,
) {
    // Observe the available facts after Phase::Publish and before writing
    // the actual outbound messages. Keep lane snapshots on their own reader.
    if let Some(sink) = sink.as_deref_mut() {
        journal.drain(sink, &authority);
    }
    for message in messages.read() {
        match message {
            Publication::State(state) => {
                states.write(*state);
                if let Some(sink) = sink.as_deref_mut() {
                    sink.record(Observation::PublishState {
                        peer: state.peer.to_bits(),
                        epoch: state.epoch,
                        tick: state.state.tick,
                        state: snapshot(state.state),
                    });
                }
            }
            Publication::Cue(cue) => {
                cues.write(*cue);
                if let Some(sink) = sink.as_deref_mut() {
                    sink.record(Observation::PublishCue {
                        peer: cue.peer.to_bits(),
                        epoch: cue.cue.epoch,
                        tick: cue.cue.tick,
                        id: cue.cue.id,
                    });
                }
            }
            Publication::Outcome(outcome) => {
                outcomes.write(outcome.clone());
            }
        }
    }
}

fn record_authority_facts<'a>(
    sink: &mut Sink,
    authority: impl Iterator<Item = &'a AuthorityFact>,
    native_refs: &mut NativeRefs,
) {
    for fact in authority {
        match *fact {
            AuthorityFact::GamePlayerSlot {
                peer,
                remote_id,
                player,
                epoch,
                slot,
                tick,
            } => sink.record(Observation::GamePlayerSlot {
                peer: peer.to_bits(),
                remote_id,
                player,
                epoch,
                slot,
                tick,
            }),
            AuthorityFact::ViewerDisplay {
                player,
                anchor_tick,
                step,
                target_tick,
                tick,
                applied,
            } => {
                sink.record(Observation::ViewerDisplay {
                    player,
                    anchor_tick,
                    step,
                    target_tick,
                    tick,
                    applied,
                });
            }
            AuthorityFact::ProtocolRefused(ref refusal) => {
                sink.record(Observation::ProtocolRefused(refusal.clone()));
            }
            AuthorityFact::ValidatedWorkerReply(reply) => {
                sink.record(Observation::ValidatedWorkerReply(reply));
            }
            #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
            AuthorityFact::GameplayTrial(fact) => {
                sink.record(Observation::GameplayTrial(fact));
            }
            #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
            AuthorityFact::GameplayTrialCollected(collection) => {
                sink.record_trial_collection(collection);
            }
            AuthorityFact::HostInputCollected {
                peer,
                epoch,
                input_sequence,
                target_tick,
                collected_tick,
                source,
            } => {
                let source = source.filter(|source| {
                    source.peer == peer
                        && source.epoch == epoch
                        && source.input_sequence == input_sequence
                        && source.target_tick == target_tick
                        && source.collected_tick == collected_tick
                });
                sink.record_collected(
                    peer.to_bits(),
                    epoch,
                    input_sequence,
                    target_tick,
                    collected_tick,
                    source,
                );
            }
            AuthorityFact::Snapshot(_) | AuthorityFact::OwnershipApplied(_) => {}
            AuthorityFact::AdmittedPeer {
                peer,
                epoch,
                player,
            } => sink.record(Observation::AdmittedPeer {
                peer: peer.to_bits(),
                epoch,
                player,
                timing: None,
            }),
            AuthorityFact::PeerActivated {
                peer,
                epoch,
                player,
                tick,
                observed_at,
            } => {
                let elapsed_ns = sink.elapsed_ns(observed_at);
                sink.record(Observation::AdmittedPeer {
                    peer: peer.to_bits(),
                    epoch,
                    player,
                    timing: Some(ActivationTiming { tick, elapsed_ns }),
                });
            }
            AuthorityFact::RetiredPeer {
                tick,
                peer,
                epoch,
                player,
                reason,
                timeout_seconds,
                idle_milliseconds,
            } => sink.record(
                PeerRetirement {
                    tick,
                    peer,
                    epoch,
                    player,
                    reason,
                    timeout_seconds,
                    idle_milliseconds,
                }
                .observation(None),
            ),
            AuthorityFact::PeerRetiredObserved {
                retirement,
                observed_at,
                old_expiry,
            } => {
                let timing = RetirementTiming {
                    elapsed_ns: sink.elapsed_ns(observed_at),
                    old_expiry_ns: old_expiry.and_then(|expiry| sink.elapsed_ns(expiry)),
                };
                sink.record(retirement.observation(Some(timing)));
            }
            AuthorityFact::NativePeerRetired {
                retirement,
                observed_at,
                old_expiry,
                reading,
                join,
            } => {
                let timing = RetirementTiming {
                    elapsed_ns: sink.elapsed_ns(observed_at),
                    old_expiry_ns: old_expiry.and_then(|expiry| sink.elapsed_ns(expiry)),
                };
                if let Some(sequence) = sink.record_with_ref(Observation::NativeRetiredPeer {
                    retirement,
                    timing,
                    reading,
                }) {
                    native_refs.record(join, sequence);
                }
            }
            AuthorityFact::NativePeerActivated {
                peer,
                epoch,
                player,
                tick,
                observed_at,
                reading,
                retirement,
            } => {
                let timing = ActivationTiming {
                    tick,
                    elapsed_ns: sink.elapsed_ns(observed_at),
                };
                let retirement_ref = native_refs.take(retirement);
                sink.record(Observation::NativeAdmittedPeer {
                    peer: peer.to_bits(),
                    epoch,
                    player,
                    timing,
                    reading,
                    retirement_ref,
                });
            }
            AuthorityFact::CommittedCue { tick, id } => {
                sink.record(Observation::CommittedCue { tick, id })
            }
        }
    }
}

fn snapshot(state: networking::ConfirmedState) -> Snapshot {
    Snapshot {
        body_id: state.body_id,
        position_mm: state.position_mm,
        owner: state.owner,
        revision: state.revision,
        contacts: state.contacts,
    }
}

pub(in crate::server) fn add_full_display_scheduler(schedule: &mut Schedule) {
    schedule.add_systems(
        schedule_full_display
            .after(super::simulation::RecordTick)
            .after(capture_tick),
    );
}

fn schedule_full_display(world: &mut World) {
    match super::sessions::presentation::advance_full_display(world) {
        Ok(Some(decision)) => {
            if let Some(mut sink) = world.get_resource_mut::<Sink>() {
                sink.record(Observation::ViewerDisplayScheduled(decision));
            }
        }
        Ok(None) => {}
        // Reported once: a refused step latches the display as failed.
        Err(reason) => eprintln!("full display scheduling failed: {reason}"),
    }
}

/// Arm provenance retention before the selected ordinary Full Host captures its first row.
pub(crate) fn arm_full_display_sources(
    world: &mut World,
    scenario_sha256: [u8; 32],
) -> Result<(), &'static str> {
    world
        .get_resource_mut::<Sink>()
        .ok_or("Full requires its native Host capture")?
        .arm_full_display(scenario_sha256)
}

pub(crate) struct FullDisplayVerdict {
    pub identity: CaptureIdentity,
    pub sequence: std::num::NonZeroU64,
    pub tick: u64,
    pub source_sha256: [u8; 32],
    pub scenario_sha256: [u8; 32],
    pub outcome: Result<FullDisplaySettings, &'static str>,
}

/// Consume the single immutable request between app updates. Transport cannot grant acceptance.
pub(crate) fn apply_full_display_request(
    world: &mut World,
    request: FullDisplayRequest,
) -> Result<FullDisplayVerdict, &'static str> {
    let tick = world
        .get_resource::<Tick>()
        .ok_or("Full Host clock unavailable")?
        .committed();
    let (identity, scenario, sources) = world
        .get_resource_mut::<Sink>()
        .ok_or("Full Host capture unavailable")?
        .take_full_display_sources()?;
    let result = if scenario != Some(request.scenario_sha256) {
        Err("Full request scenario differs from the Host selection")
    } else if world
        .get_resource::<State<SessionState>>()
        .is_some_and(|state| *state.get() == SessionState::Open)
        && world.get_resource::<Boot>().is_some_and(|boot| boot.online)
    {
        super::sessions::presentation::decide_full_display(identity, tick, &request, &sources)
            .and_then(|(settings, admission)| {
                FullDisplaySettings::bind(world, &request.expected, settings, admission)?;
                super::sessions::presentation::accepted_full_display(world)
                    .ok_or("Full settings were not retained")
            })
    } else {
        Err("Full Host session is not open and online")
    };
    let source_sha256 = request.source_sha256;
    let scenario_sha256 = request.scenario_sha256;
    let sequence = world
        .resource_mut::<Sink>()
        .record_with_ref(Observation::ViewerDisplaySettings {
            tick,
            request,
            accepted: result.as_ref().ok().cloned(),
            refusal: result.as_ref().err().copied(),
        })
        .and_then(std::num::NonZeroU64::new)
        .ok_or("Full settings verdict could not be queued")?;
    Ok(FullDisplayVerdict {
        identity,
        sequence,
        tick,
        source_sha256,
        scenario_sha256,
        outcome: result,
    })
}

fn capture_tick(
    trace: Res<super::simulation::Trace>,
    mut lane: MessageReader<LaneSample>,
    mut authority: MessageReader<AuthorityFact>,
    sink: Option<ResMut<Sink>>,
) {
    let Some(mut sink) = sink else {
        return;
    };
    let Some(record) = trace.records().back() else {
        return;
    };
    let mut samples = lane.read();
    let physical = samples.next().copied();
    let contacts = match physical {
        Some(sample)
            if samples.count() == 0
                && sample.tick == record.tick
                && sample.x_mm == record.after_x_mm =>
        {
            Some(sample.contacts)
        }
        _ => None,
    };
    let mut state = None;
    let mut state_count = 0;
    let mut take = None;
    let mut take_count = 0;
    for fact in authority.read() {
        match *fact {
            AuthorityFact::Snapshot(candidate) => {
                state_count += 1;
                state = Some(candidate);
            }
            AuthorityFact::OwnershipApplied(candidate) if candidate.tick == record.tick => {
                take_count += 1;
                take = Some(candidate);
            }
            _ => {}
        }
    }
    let (state, snapshot_status) = match (state_count, state, contacts) {
        (_, _, None) => (None, "missingOrAmbiguousLane"),
        (0, _, _) => (None, "missingAuthority"),
        (1, Some(state), Some(contacts))
            if state.tick == record.tick
                && state.position_mm == [record.after_x_mm, 0, 0]
                && state.contacts == contacts =>
        {
            (Some(snapshot(state)), "observed")
        }
        (1, _, _) => (None, "mismatchedAuthority"),
        _ => (None, "ambiguousAuthority"),
    };
    let commit_ref = sink.record_with_ref(Observation::lane_commit(
        record,
        contacts,
        state,
        snapshot_status,
    ));
    let (Some(commit_ref), Some(state)) = (commit_ref, state) else {
        return;
    };
    use networking::Action;
    if let Some(take) = take.filter(|take| {
        take_count == 1
            && take.source.action == Action::Take
            && take.after_owner == state.owner
            && take.after_revision == state.revision
    }) {
        sink.record_applied(
            take.source,
            record.tick,
            commit_ref,
            state.body_id,
            observations::AppliedLaneResult::Take(take),
        );
    }
    if let (Some(source), Some(request_id), Some(direction)) = (
        record.motion_source,
        record.request_id,
        record.committed_direction,
    ) && record.motion == super::simulation::MotionOutcome::Queued
        && ((direction == 1
            && source.action == Action::Move(1)
            && record.after_x_mm > record.before_x_mm)
            || (direction == -1
                && source.action == Action::Move(-1)
                && record.after_x_mm < record.before_x_mm))
    {
        sink.record_applied(
            source,
            record.tick,
            commit_ref,
            state.body_id,
            observations::AppliedLaneResult::Motion {
                request_id,
                before_x_mm: record.before_x_mm,
                after_x_mm: record.after_x_mm,
            },
        );
    }
}

// PROPOSED ONLY. Append at game/server/live/mod.rs module scope after signed approvals.
#[cfg(all(test,feature="server",windows,target_arch="x86_64",debug_assertions,not(any(feature="gameplay-trial",feature="test-incompatible-client"))))]
mod deadline_installer_tests {
    use super::*;
    use std::io::Write;
    use std::os::windows::ffi::OsStrExt;
    include!("cases/deadline_installer_invalid_intent.rs");
    include!("cases/deadline_installer_missing_recorder.rs");
    include!("cases/deadline_installer_missing_sink.rs");
    include!("cases/deadline_installer_crossed_capture.rs");
    include!("cases/deadline_installer_crossed_trace.rs");
    include!("cases/deadline_installer_crossed_root.rs");
    include!("cases/deadline_installer_occupied_sidecar.rs");
    include!("cases/deadline_installer_single_arm.rs");
    include!("cases/deadline_recorder_default_no_trace.rs");
}
