use std::{
    fs::{File, OpenOptions},
    io::{self, BufWriter, Write},
    path::Path,
    sync::mpsc::{self, Receiver, SyncSender},
    thread::{self, JoinHandle},
    time::Instant,
};

use bevy::prelude::Resource;

use super::PeerRetirementReason;
#[cfg(debug_assertions)]
use crate::runtime::supervisor::{QualificationObservation, QualificationRefusal};
use crate::shared::diagnostics::CaptureIdentity;

const CAPACITY: usize = 4096;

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

pub(super) enum Observation {
    LaneCommit {
        tick: u64,
        request_id: Option<u64>,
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

enum WriterMessage {
    Row(Sequenced),
    End {
        attempted: u64,
        incomplete_ticks: u64,
        worker_telemetry_drops: u64,
        last_tick: u64,
        stop_complete: bool,
    },
}

#[derive(Resource)]
pub(super) struct Sink {
    origin: Instant,
    sender: SyncSender<WriterMessage>,
    handle: Option<JoinHandle<io::Result<()>>>,
    attempted: u64,
    incomplete_ticks: u64,
    last_tick: u64,
}

impl Sink {
    pub(super) fn open(path: &Path, identity: CaptureIdentity) -> io::Result<Self> {
        let origin = Instant::now();
        let file = OpenOptions::new().write(true).create_new(true).open(path)?;
        let (sender, receiver) = mpsc::sync_channel(CAPACITY);
        let handle = thread::Builder::new()
            .name("authority-observations".into())
            .spawn(move || write(file, identity, receiver))?;
        Ok(Self {
            origin,
            sender,
            handle: Some(handle),
            attempted: 0,
            incomplete_ticks: 0,
            last_tick: 0,
        })
    }

    /// Convert an observation to this capture's local monotonic clock.
    pub(super) fn elapsed_ns(&self, observed_at: Instant) -> Option<u64> {
        let elapsed = observed_at.checked_duration_since(self.origin)?;
        u64::try_from(elapsed.as_nanos()).ok()
    }

    pub(super) fn record(&mut self, observation: Observation) {
        if let Observation::LaneCommit { tick, snapshot, .. } = &observation {
            if snapshot.is_none() || *tick != self.last_tick.saturating_add(1) {
                self.incomplete_ticks += 1;
            }
            self.last_tick = *tick;
        }
        self.attempted += 1;
        // Count even a rejected enqueue. A successful footer will account for
        // the lost rows, and a stopped writer cannot yield a complete footer.
        let _ = self.sender.try_send(WriterMessage::Row(Sequenced {
            sequence: self.attempted,
            observation,
        }));
    }

    pub(super) fn finish(
        mut self,
        worker_telemetry_drops: u64,
        stop_complete: bool,
    ) -> io::Result<()> {
        let sent = self.sender.send(WriterMessage::End {
            attempted: self.attempted,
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

fn row(writer: &mut impl Write, row: Sequenced) -> io::Result<()> {
    write!(writer, "{{\"sequence\":{}", row.sequence)?;
    match row.observation {
        Observation::LaneCommit {
            tick,
            request_id,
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
                ",\"kind\":\"laneCommit\",\"tick\":{tick},\"requestId\":{},\"beforeXMm\":{before_x_mm},\"afterXMm\":{after_x_mm},\"contacts\":{},\"began\":{began},\"ended\":{ended},\"overlapping\":{overlapping},\"snapshot\":{},\"snapshotStatus\":\"{snapshot_status}\"",
                optional(request_id),
                optional(contacts),
                optional(snapshot)
            )?;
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
                ",\"kind\":\"worker\",\"tick\":{tick},\"requestTick\":{request_tick},\"workerPid\":{},\"requestId\":{request_id},\"incarnation\":{incarnation},\"returnedRequestId\":{},\"returnedIncarnation\":{},\"outcome\":\"{outcome}\",\"failure\":{}",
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
            startup,
            recovery,
        } => {
            write!(
                writer,
                ",\"kind\":\"workerReady\",\"incarnation\":{incarnation},\"workerPid\":{pid},\"startupNs\":{},\"recoveryNs\":{}",
                startup.as_nanos(),
                optional(recovery.map(|time| time.as_nanos()))
            )?;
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

fn write(
    file: File,
    identity: CaptureIdentity,
    receiver: Receiver<WriterMessage>,
) -> io::Result<()> {
    let mut writer = BufWriter::new(file);
    writeln!(
        writer,
        "{{\"kind\":\"authorityCapture\",\"schemaVersion\":1,\"runId\":{},\"sessionId\":{},\"process\":{}}}",
        identity.run_id, identity.session_id, identity.process
    )?;
    let mut written = 0;
    while let Ok(message) = receiver.recv() {
        match message {
            WriterMessage::Row(record) => {
                row(&mut writer, record)?;
                written += 1;
            }
            WriterMessage::End {
                attempted,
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
                writeln!(
                    writer,
                    "{{\"kind\":\"end\",\"attempted\":{attempted},\"written\":{written},\"droppedRecords\":{dropped},\"incompleteTicks\":{incomplete_ticks},\"workerTelemetryDrops\":{worker_telemetry_drops},\"lastTick\":{last_tick},\"stopComplete\":{stop_complete},\"complete\":{complete}}}"
                )?;
                return writer.flush();
            }
        }
    }
    writer.flush()
}
