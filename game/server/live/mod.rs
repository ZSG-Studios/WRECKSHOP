use std::{
    env,
    path::PathBuf,
    time::{Duration, Instant},
};

use bevy::prelude::*;
use lightyear::prelude::server::{NetcodeConfig, NetcodeServer, Started, Stopped};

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
    sessions::SessionState,
    simulation::{Phase, Tick},
};

mod observations;
pub(crate) mod worker;
use observations::{ActivationTiming, Observation, RetirementTiming, Sink, Snapshot, WorkerFault};
use worker::{ExchangeResult, REPLY_BUDGET, Telemetry, Worker, WorkerConfig};

const STARTUP_TIMEOUT: Duration = Duration::from_secs(10);
const PACE: Duration = Duration::from_millis(1);
const MOVEMENT_FUEL: u64 = 100_000;
const MOVEMENT_EPOCHS: u64 = 100;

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

/// Produced only by the reviewed authority adapter.
#[derive(Message)]
pub(crate) enum AuthorityFact {
    Snapshot(networking::ConfirmedState),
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
    CommittedCue {
        tick: u64,
        id: u64,
    },
}

impl AuthorityFact {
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
    let recorder = Recorder::open(&PathBuf::from(path), identity)
        .map_err(|error| format!("could not open authority timing capture: {error}"))?;
    let sink = Sink::open(&PathBuf::from(sidecar), identity)
        .map_err(|error| format!("could not open authority gameplay capture: {error}"))?;
    app.insert_resource(recorder).insert_resource(sink);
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
    let exit = loop {
        let start = Instant::now();
        app.update();
        if let Some(exit) = app.should_exit() {
            break exit;
        }
        if let Some(wait) = PACE.checked_sub(start.elapsed()) {
            std::thread::sleep(wait);
        }
    };
    let session_closed =
        *app.world().resource::<State<SessionState>>().get() == SessionState::Closed;
    let endpoint_stopped = app
        .world()
        .get_resource::<Boot>()
        .map(|boot| app.world().get::<Stopped>(boot.endpoint).is_some());
    let tick = app.world().resource::<Tick>().committed();
    let debt = app.world().resource::<Tick>().outstanding();
    let mut worker = app.world_mut().remove_resource::<Worker>();
    let worker_at_app_exit = worker.as_ref().and_then(Worker::shutdown_complete);
    let worker_shutdown = worker.as_ref().and_then(finish_worker);
    let worker_drops = worker.as_ref().map_or(0, Worker::dropped_telemetry);
    let stop_complete = exit.is_success()
        && session_closed
        && debt == 0
        && endpoint_stopped == Some(true)
        && worker_at_app_exit == Some(true);
    let gameplay = app.world_mut().remove_resource::<Sink>().map(|mut sink| {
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
    if exit.is_success() && !stop_complete {
        eprintln!("host exited without a complete operator stop");
        return AppExit::error();
    }
    exit
}

fn finish_worker(worker: &Worker) -> Option<bool> {
    if let Some(result) = worker.shutdown_complete() {
        return Some(result);
    }
    // EN3 owns the actual operator stop. This is bounded cleanup after exit,
    // which cannot promote a failed or unobserved stop to a clean one.
    worker.request_shutdown();
    let deadline = Instant::now() + Duration::from_millis(500);
    while Instant::now() < deadline {
        if let Some(result) = worker.shutdown_complete() {
            return Some(result);
        }
        std::thread::sleep(PACE);
    }
    worker.shutdown_complete()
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
    if started.contains(boot.endpoint) && worker.incarnation().is_some() {
        boot.online = true;
        next.set(SessionState::Open);
    } else if Instant::now() >= boot.deadline {
        eprintln!(
            "live host did not reach transport and worker readiness before its startup deadline"
        );
        exit.write(AppExit::error());
    }
}

fn report_online() {
    println!("wreckshop server online");
}

fn drain_worker_lifecycle(
    mut worker: ResMut<Worker>,
    mut output: MessageWriter<WorkerLifecycle>,
    mut sink: Option<ResMut<Sink>>,
) {
    for _ in 0..32 {
        let Some(event) = worker.poll_telemetry() else {
            break;
        };
        if let Some(sink) = sink.as_deref_mut() {
            sink.record(lifecycle_observation(event));
        }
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
            cold,
            recovery,
        } => Observation::WorkerReady {
            incarnation,
            pid,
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
    mut recorder: Option<ResMut<Recorder>>,
    mut sink: Option<ResMut<Sink>>,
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
            && let Some(recorder) = recorder.as_deref_mut()
        {
            use crate::shared::diagnostics::{Link, LinkPhase, Sample};
            recorder.record(Sample::Link(Link {
                phase: LinkPhase::WorkerReply,
                epoch: None,
                input_sequence: None,
                request_id: Some(result.envelope.request),
                tick: Some(tick.current()),
                frame: None,
            }));
        }
        if let Some(sink) = sink.as_deref_mut() {
            let outcome = match result.outcome {
                worker::Outcome::Reply(_) => "reply",
                worker::Outcome::Fault(_) => "fault",
                worker::Outcome::Expired => "expired",
                worker::Outcome::Busy => "busy",
                worker::Outcome::Unavailable => "unavailable",
            };
            sink.record(Observation::Worker {
                tick: tick.current(),
                request_tick: request.envelope.tick,
                worker_pid: result.worker_pid,
                request_id: request.envelope.request,
                incarnation: request.envelope.incarnation,
                returned_request_id: (outcome == "reply").then_some(result.envelope.request),
                returned_incarnation: (outcome == "reply").then_some(result.envelope.incarnation),
                outcome,
                failure: match result.outcome {
                    worker::Outcome::Fault(failure) => Some(worker_fault(failure)),
                    _ => None,
                },
            });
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

fn publish(
    mut messages: MessageReader<Publication>,
    mut sink: Option<ResMut<Sink>>,
    mut states: MessageWriter<PublishState>,
    mut cues: MessageWriter<PublishCue>,
    mut outcomes: MessageWriter<PublishOutcome>,
) {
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

fn snapshot(state: networking::ConfirmedState) -> Snapshot {
    Snapshot {
        body_id: state.body_id,
        position_mm: state.position_mm,
        owner: state.owner,
        revision: state.revision,
        contacts: state.contacts,
    }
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
    for fact in authority.read() {
        match *fact {
            AuthorityFact::Snapshot(candidate) => {
                state_count += 1;
                state = Some(candidate);
            }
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
            AuthorityFact::CommittedCue { tick, id } => {
                sink.record(Observation::CommittedCue { tick, id })
            }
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
    sink.record(Observation::LaneCommit {
        tick: record.tick,
        request_id: record.request_id,
        before_x_mm: record.before_x_mm,
        after_x_mm: record.after_x_mm,
        contacts,
        began: record.began,
        ended: record.ended,
        overlapping: record.overlapping,
        snapshot: state,
        snapshot_status,
    });
}
