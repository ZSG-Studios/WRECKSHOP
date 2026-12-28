//! Finite, explicitly enabled local development controls. Never a wire endpoint.
use super::{Authority, SessionPolicy};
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
    waiting: bool,
}
impl Bridge {
    pub(super) fn poll(&mut self, directory: &Path) -> io::Result<()> {
        if self.next > IDS.len() as u32 {
            return Ok(());
        }
        if self.waiting {
            match self.replies.try_recv() {
                Ok((sequence, receipt)) if sequence == self.next => {
                    let bytes = receipt.bytes();
                    super::issuer::write_private(
                        &directory.join(format!("control-{sequence}.reply")),
                        &bytes,
                    )?;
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
                    let bytes = super::issuer::read_private(&path)?;
                    let request: Request = toml::from_str(
                        std::str::from_utf8(&bytes)
                            .map_err(|_| io::Error::other("control encoding refused"))?,
                    )
                    .map_err(|_| io::Error::other("control grammar refused"))?;
                    if request.control != IDS[self.next as usize - 1] || request.before_tick == 0 {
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
    restarting: bool,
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
    app.insert_resource(LocalControls {
        requests: Mutex::new(request_rx),
        replies: reply_tx,
        module: copy_module(module),
        ceiling,
        expected_build,
        enabled: true,
        pending: None,
        restarting: false,
        identity: ids,
        probe: Probe::None,
        probe_until: 0,
        resume_after: 0,
        loss: None,
    })
    .add_systems(Update, drive.run_if(in_state(SessionState::Open)));
    Ok(Some(Bridge {
        requests: request_tx,
        replies: reply_rx,
        next: 1,
        waiting: false,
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
) {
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
                match worker.shutdown_complete() {
                    Some(true) if !local.restarting => {
                        match Worker::start(
                            copy_module(&local.module),
                            WorkerConfig {
                                executable: None,
                                expected_build: local.expected_build,
                                instance: 1,
                                fuel: 100_000,
                                epochs: 100,
                                startup_timeout: Duration::from_secs(10),
                            },
                        ) {
                            Ok(replacement) => {
                                *worker = replacement;
                                local.restarting = true;
                                local.resume_after = tick.current().saturating_add(1);
                                lane.seed_overlap_on_next_tick();
                            }
                            Err(_) => reason = Some("verified addon restoration failed"),
                        }
                    }
                    Some(false) => reason = Some("addon shutdown failed"),
                    _ => (),
                }
                if local.restarting
                    && worker.incarnation().is_some()
                    && tick.current() >= local.resume_after
                {
                    local.enabled = true;
                    local.restarting = false;
                } else if reason.is_none() {
                    pending = true;
                }
            }
            // Additions are accepted now but applied at the next Collect. Do not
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
    let _ = local.replies.try_send((sequence, receipt));
}
