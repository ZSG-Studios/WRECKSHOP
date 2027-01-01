//! Server-side transport for a prepared movement request. Authority, committed
//! state and simulation effects stay with the caller.

use crate::runtime::{
    bindings::{
        Record,
        live::{Envelope, Load, Profile},
    },
    selection::Module,
    supervisor::{Completion, Config, ExchangeMode, SILENCE_TIMEOUT, SubmitError, Supervisor},
};
use bevy::prelude::Resource;
use sha2::{Digest, Sha256};
use std::{
    fs::File,
    io::{self, Read},
    path::{Path, PathBuf},
    time::{Duration, Instant},
};

pub(crate) use crate::runtime::supervisor::{BootPhase, BootSample, BootTrace};
pub(crate) use crate::runtime::supervisor::{Failure, REPLY_BUDGET, Telemetry, WorkerIdentity};
pub(crate) use crate::runtime::supervisor::{DeadlinePoint, DeadlineSelection, DeadlineTrace};

#[cfg(debug_assertions)]
pub(in crate::server) use crate::runtime::supervisor::{
    QualificationObservation, QualificationRefusal,
};

pub(crate) struct WorkerConfig {
    pub(crate) executable: Option<PathBuf>,
    pub(crate) expected_build: Option<[u8; 32]>,
    pub(crate) instance: u64,
    pub(crate) fuel: u64,
    pub(crate) epochs: u64,
    pub(crate) startup_timeout: Duration,
}

#[derive(Clone, Copy, Debug)]
pub(crate) enum Outcome {
    Reply(Record),
    Fault(Failure),
    Expired,
    Busy,
    Unavailable,
}

#[derive(Clone, Copy, Debug)]
pub(crate) struct ExchangeResult {
    pub(crate) envelope: Envelope,
    /// Process targeted by an accepted enqueue, regardless of delivery.
    pub(crate) worker_pid: Option<u32>,
    pub(crate) elapsed: Duration,
    pub(crate) outcome: Outcome,
}

#[derive(Resource)]
pub(crate) struct Worker {
    supervisor: Supervisor,
}

impl Worker {
    pub(crate) fn select_deadline_trace(&self,trace:std::sync::Arc<DeadlineTrace>)->io::Result<()> {
        self.supervisor.select_deadline_trace(trace)
    }
    pub(crate) fn deadline_point(&self,envelope:Envelope,deadline:Instant,at:Instant,stage:&'static str) {
        self.supervisor.deadline_point(envelope,None,deadline,Some(at),stage,"observed",None);
    }
    /// Prepare the local artifact identity and launch the controller before
    /// entering FixedUpdate. Readiness is reported separately after Loaded.
    pub(crate) fn start(module: Module, config: WorkerConfig) -> io::Result<Self> {
        Self::start_inner(module, config, None)
    }

    pub(crate) fn start_observed(
        module: Module,
        config: WorkerConfig,
        trace: BootTrace,
    ) -> io::Result<Self> {
        BootTrace::record(
            Some(&trace),
            BootPhase::ConstructorEntered,
            None,
            None,
            None,
        );
        let result = Self::start_inner(module, config, Some(trace.clone()));
        BootTrace::record(
            Some(&trace),
            BootPhase::ConstructorReturned,
            None,
            None,
            Some(result.is_ok()),
        );
        result
    }

    fn start_inner(
        module: Module,
        config: WorkerConfig,
        boot_trace: Option<BootTrace>,
    ) -> io::Result<Self> {
        let worker = match config.executable {
            Some(path) => std::path::absolute(path)?,
            None => std::env::current_exe()?
                .with_file_name(format!("wreckshop-worker{}", std::env::consts::EXE_SUFFIX)),
        };
        let build = executable_digest(&worker)?;
        if config
            .expected_build
            .is_some_and(|expected| expected != build)
        {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "live worker build does not match its expected digest",
            ));
        }

        let length = u32::try_from(module.bytes.len()).map_err(|_| {
            io::Error::new(
                io::ErrorKind::InvalidInput,
                "live module length exceeds u32",
            )
        })?;
        let trace_file = std::env::var_os("WRECKSHOP_WORKER_LOG")
            .map(|path| {
                if path.is_empty() {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidInput,
                        "empty live worker trace path",
                    ));
                }
                std::path::absolute(path)
            })
            .transpose()?;
        let supervisor = Supervisor::start(Config {
            worker,
            trace_file,
            boot_trace,
            build,
            module: module.bytes,
            load: Load {
                instance: config.instance,
                digest: module.digest,
                length,
                profile: Profile::Direct,
                fuel: config.fuel,
                epochs: config.epochs,
            },
            startup_timeout: config.startup_timeout,
            silence_timeout: SILENCE_TIMEOUT,
        })?;
        Ok(Self { supervisor })
    }

    pub(crate) fn incarnation(&self) -> Option<u64> {
        self.supervisor.incarnation()
    }

    pub(crate) fn identity(&self) -> Option<WorkerIdentity> {
        self.supervisor.identity()
    }

    pub(crate) fn request_shutdown(&self) {
        self.supervisor.request_shutdown();
    }

    pub(crate) fn shutdown_complete(&self) -> Option<bool> {
        self.supervisor.shutdown_complete()
    }

    pub(crate) fn poll_telemetry(&mut self) -> Option<Telemetry> {
        self.supervisor.poll_telemetry()
    }

    pub(crate) fn dropped_telemetry(&self) -> u64 {
        self.supervisor.dropped_telemetry()
    }

    /// The caller supplies a single absolute deadline shared by all work for
    /// this tick. The local cap also bounds a call with a longer deadline.
    pub(crate) fn exchange(
        &mut self,
        envelope: Envelope,
        record: Record,
        deadline: Instant,
    ) -> ExchangeResult {
        self.exchange_inner(envelope, record, deadline, ExchangeMode::Normal)
    }

    /// Only the native local qualification path selects this mode. It still
    /// submits the prepared request through the ordinary supervisor channel.
    #[cfg(debug_assertions)]
    pub(in crate::server) fn exchange_with_owned_worker_loss(
        &mut self,
        envelope: Envelope,
        record: Record,
        deadline: Instant,
    ) -> ExchangeResult {
        self.exchange_inner(envelope, record, deadline, ExchangeMode::OwnedWorkerLoss)
    }

    #[cfg(debug_assertions)]
    pub(in crate::server) fn poll_qualification(&mut self) -> Option<QualificationObservation> {
        self.supervisor.poll_qualification()
    }

    fn exchange_inner(
        &mut self,
        envelope: Envelope,
        record: Record,
        deadline: Instant,
        mode: ExchangeMode,
    ) -> ExchangeResult {
        if !self.supervisor.deadline_capture_selected(){return self.exchange_ordinary(envelope,record,deadline,mode);}
        let started = Instant::now();
        let requested_envelope=envelope;
        let caller_deadline=deadline;
        let deadline = deadline.min(started + REPLY_BUDGET);

        let mut observed_envelope = envelope;
        let mut worker_pid = None;
        let mut final_sample=None;
        let outcome = if started >= deadline {
            Outcome::Expired
        } else {
            // Every prior call already returned a verdict. Poll once so a
            // drained late exchange can free the physical slot.
            let _ = self.supervisor.poll_reply();
            match self
                .supervisor
                .try_exchange(envelope, record, deadline, mode)
            {
                Ok(identity) => {
                    worker_pid = Some(identity.pid);
                    // Poll until the absolute cutoff without sleeping past a
                    // short budget or waiting on a transport/OS handle.
                    loop {
                        let completion = self.supervisor.poll_reply();
                        let checked_at=Instant::now();
                        if let Some(outcome)=finish_worker_poll(completion,checked_at,deadline,&mut observed_envelope) {
                            final_sample=Some((checked_at,completion));
                            break outcome;
                        }
                        std::hint::spin_loop();
                    }
                }
                Err(SubmitError::Busy) => Outcome::Busy,
                Err(SubmitError::Unavailable) => Outcome::Unavailable,
                Err(SubmitError::Expired) => Outcome::Expired,
            }
        };
        let elapsed=started.elapsed();
        self.supervisor.flush_deadline_points();
        self.supervisor.deadline_point(requested_envelope,worker_pid,deadline,Some(started),"exchange-entry","observed",None);
        self.supervisor.deadline_point(requested_envelope,worker_pid,deadline,Some(caller_deadline),"caller-deadline","absolute-bound",None);
        if let Some((at,completion))=final_sample {
            let disposition=match outcome {Outcome::Reply(_)=>"reply",Outcome::Expired=>"expired",Outcome::Fault(_)=>"fault",Outcome::Unavailable=>"unavailable",Outcome::Busy=>"busy"};
            let observed=completion.map(|value|match value {Completion::Reply {envelope,..}|Completion::Expired {envelope,..}|Completion::Unavailable {envelope,..}|Completion::Failed {envelope,..}=>envelope});
            self.supervisor.deadline_point(requested_envelope,worker_pid,deadline,Some(at),"host-final-check",disposition,observed);
        }
        self.supervisor.deadline_point(envelope,worker_pid,deadline,None,"host-final-outcome",
            match outcome {Outcome::Reply(_)=>"reply",Outcome::Expired=>"expired",Outcome::Fault(_)=>"fault",
                Outcome::Busy=>"busy",Outcome::Unavailable=>"unavailable"},None);
        ExchangeResult {
            envelope: observed_envelope,
            worker_pid,
            elapsed,
            outcome,
        }
    }
    fn exchange_ordinary(
        &mut self,
        envelope: Envelope,
        record: Record,
        deadline: Instant,
        mode: ExchangeMode,
    ) -> ExchangeResult {
        let started = Instant::now();
        let deadline = deadline.min(started + REPLY_BUDGET);
        let mut observed_envelope = envelope;
        let mut worker_pid = None;
        let outcome = if started >= deadline {
            Outcome::Expired
        } else {
            // Every prior call already returned a verdict. Poll once so a
            // drained late exchange can free the physical slot.
            let _ = self.supervisor.poll_reply();
            match self
                .supervisor
                .try_exchange(envelope, record, deadline, mode)
            {
                Ok(identity) => {
                    worker_pid = Some(identity.pid);
                    // Poll until the absolute cutoff without sleeping past a
                    // short budget or waiting on a transport/OS handle.
                    loop {
                        let completion = self.supervisor.poll_reply();
                        if Instant::now() >= deadline {
                            break Outcome::Expired;
                        }
                        match completion {
                            Some(Completion::Reply {
                                envelope, record, ..
                            }) => {
                                observed_envelope = envelope;
                                break Outcome::Reply(record);
                            }
                            Some(Completion::Failed { reason, .. }) => {
                                break Outcome::Fault(reason);
                            }
                            Some(Completion::Expired { .. }) => break Outcome::Expired,
                            Some(Completion::Unavailable { .. }) => break Outcome::Unavailable,
                            None => std::hint::spin_loop(),
                        }
                    }
                }
                Err(SubmitError::Busy) => Outcome::Busy,
                Err(SubmitError::Unavailable) => Outcome::Unavailable,
                Err(SubmitError::Expired) => Outcome::Expired,
            }
        };
        ExchangeResult {
            envelope: observed_envelope,
            worker_pid,
            elapsed: started.elapsed(),
            outcome,
        }
    }
}

// The L129 fixtures call these exact production decisions; no alternate budget.
#[cfg(test)]
fn call_deadline(started:Instant,caller_deadline:Instant)->Option<Instant> {
    let deadline=caller_deadline.min(started+REPLY_BUDGET);
    (started<deadline).then_some(deadline)
}
fn finish_worker_poll(completion:Option<Completion>,observed_at:Instant,deadline:Instant,
    observed_envelope:&mut Envelope)->Option<Outcome>
{
    if observed_at>=deadline {return Some(Outcome::Expired);}
    match completion? {
        Completion::Reply {envelope,record,..}=>{*observed_envelope=envelope;Some(Outcome::Reply(record))},
        Completion::Failed {reason,..}=>Some(Outcome::Fault(reason)),
        Completion::Expired {..}=>Some(Outcome::Expired),
        Completion::Unavailable {..}=>Some(Outcome::Unavailable),
    }
}
fn executable_digest(path: &Path) -> io::Result<[u8; 32]> {
    let mut file = File::open(path)?;
    let mut hash = Sha256::new();
    let mut bytes = [0_u8; 16 * 1024];
    loop {
        let count = file.read(&mut bytes)?;
        if count == 0 {
            return Ok(hash.finalize().into());
        }
        hash.update(&bytes[..count]);
    }
}

#[cfg(test)]
mod timing_controls {
    use super::*;
    include!("cases/worker/preparation_consumes_the_original_absolute_budget.rs");
    include!("cases/worker/a_dequeued_reply_must_pass_the_final_host_cutoff.rs");
}
