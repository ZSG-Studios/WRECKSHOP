//! A single construction slot. The executor owns disposal until a timely
//! poll transfers the result to the caller.

use std::{
    io,
    panic::{AssertUnwindSafe, catch_unwind},
    sync::{
        Arc, Mutex,
        atomic::{AtomicBool, AtomicU8, Ordering},
        mpsc::{self, Receiver, Sender, SyncSender, TryRecvError, TrySendError},
    },
    thread::{self, JoinHandle},
    time::Instant,
};

type Task = Box<dyn FnOnce() + Send>;

const RUNNING: u8 = 0;
const FINISHED: u8 = 1;
const ABORTED: u8 = 2;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum StartError {
    Busy,
    Expired,
    Unavailable,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum CancelReason {
    Expired,
    Stopped,
}

pub(crate) enum ConstructionPoll<T, E> {
    Idle,
    Pending,
    Draining(CancelReason),
    Completed(Result<T, E>),
    Cancelled(CancelReason),
    Aborted,
}

struct Shared<T, E> {
    result: Mutex<Option<Result<T, E>>>,
    terminal: AtomicU8,
}

struct Job<T, E> {
    shared: Arc<Shared<T, E>>,
    deadline: Instant,
    wake: Option<Sender<()>>,
    cancelled: Option<CancelReason>,
}

#[derive(Clone)]
pub(crate) struct ConstructionExit {
    thread: Arc<JoinHandle<()>>,
    aborted: Arc<AtomicBool>,
}

impl ConstructionExit {
    /// Some(true) means the executor exited without a job unwind. The
    /// integration remains responsible for outcome reporting by its disposer.
    pub(crate) fn poll(&self) -> Option<bool> {
        self.thread
            .is_finished()
            .then(|| !self.aborted.load(Ordering::Acquire))
    }
}

pub(crate) struct ConstructionSlot<T, E> {
    tasks: SyncSender<Task>,
    job: Option<Job<T, E>>,
    exit: ConstructionExit,
}

impl<T: Send + 'static, E: Send + 'static> ConstructionSlot<T, E> {
    /// Create once at boot, outside the engine update.
    pub(crate) fn new() -> io::Result<Self> {
        let (tasks, work) = mpsc::sync_channel::<Task>(1);
        let thread = thread::Builder::new()
            .name("wreck-construction".into())
            .spawn(move || {
                for task in work {
                    task();
                }
            })?;
        Ok(Self {
            tasks,
            job: None,
            exit: ConstructionExit {
                thread: Arc::new(thread),
                aborted: Arc::new(AtomicBool::new(false)),
            },
        })
    }

    pub(crate) fn exit_observer(&self) -> ConstructionExit {
        self.exit.clone()
    }

    /// Close submission and signal pending disposal, without waiting.
    pub(crate) fn shutdown(self) -> ConstructionExit {
        self.exit_observer()
    }

    pub(crate) fn start(
        &mut self,
        deadline: Instant,
        construct: impl FnOnce() -> Result<T, E> + Send + 'static,
        dispose: impl FnOnce(T) + Send + 'static,
    ) -> Result<(), StartError> {
        if self.job.is_some() {
            return Err(StartError::Busy);
        }
        if Instant::now() >= deadline {
            return Err(StartError::Expired);
        }
        let shared = Arc::new(Shared {
            result: Mutex::new(None),
            terminal: AtomicU8::new(RUNNING),
        });
        let owner = Arc::clone(&shared);
        let aborted = Arc::clone(&self.exit.aborted);
        // Dropping the only sender wakes the executor after transfer or stop.
        let (wake, cancellation) = mpsc::channel();
        let task = Box::new(move || {
            let result = catch_unwind(AssertUnwindSafe(|| {
                run_job(&owner, deadline, cancellation, construct, dispose);
            }));
            let terminal = if result.is_ok() {
                FINISHED
            } else {
                aborted.store(true, Ordering::Release);
                ABORTED
            };
            owner.terminal.store(terminal, Ordering::Release);
        });
        self.tasks.try_send(task).map_err(|error| match error {
            TrySendError::Full(_) => StartError::Busy,
            TrySendError::Disconnected(_) => StartError::Unavailable,
        })?;
        self.job = Some(Job {
            shared,
            deadline,
            wake: Some(wake),
            cancelled: None,
        });
        Ok(())
    }

    pub(crate) fn cancel(&mut self) {
        if let Some(job) = &mut self.job {
            let reason = if Instant::now() >= job.deadline {
                CancelReason::Expired
            } else {
                CancelReason::Stopped
            };
            job.cancel(reason);
        }
    }

    pub(crate) fn poll(&mut self) -> ConstructionPoll<T, E> {
        let Some(job) = &mut self.job else {
            return ConstructionPoll::Idle;
        };
        let result = job.poll();
        match result {
            ConstructionPoll::Completed(_)
            | ConstructionPoll::Cancelled(_)
            | ConstructionPoll::Aborted => self.job = None,
            _ => {}
        }
        result
    }
}

impl<T, E> Job<T, E> {
    fn cancel(&mut self, reason: CancelReason) {
        self.cancelled.get_or_insert(reason);
        self.wake = None;
    }

    fn poll(&mut self) -> ConstructionPoll<T, E> {
        if self.cancelled.is_none() {
            let result = if let Ok(mut result) = self.shared.result.try_lock() {
                if Instant::now() < self.deadline {
                    result.take()
                } else {
                    None
                }
            } else {
                None
            };
            if let Some(result) = result {
                return ConstructionPoll::Completed(result);
            }
            if Instant::now() >= self.deadline {
                self.cancel(CancelReason::Expired);
            }
        }

        match (self.shared.terminal.load(Ordering::Acquire), self.cancelled) {
            (ABORTED, _) => ConstructionPoll::Aborted,
            (FINISHED, Some(reason)) => ConstructionPoll::Cancelled(reason),
            (_, Some(reason)) => ConstructionPoll::Draining(reason),
            _ => ConstructionPoll::Pending,
        }
    }
}

fn run_job<T, E>(
    shared: &Shared<T, E>,
    deadline: Instant,
    cancellation: Receiver<()>,
    construct: impl FnOnce() -> Result<T, E>,
    dispose: impl FnOnce(T),
) {
    if Instant::now() >= deadline
        || matches!(cancellation.try_recv(), Err(TryRecvError::Disconnected))
    {
        return;
    }

    let result = construct();
    let result = if Instant::now() < deadline {
        *shared.result.lock().expect("construction result slot") = Some(result);
        let _ = cancellation.recv_timeout(deadline.saturating_duration_since(Instant::now()));
        shared
            .result
            .lock()
            .expect("construction result slot")
            .take()
    } else {
        Some(result)
    };

    // A published result stays owned by this side unless a timely poll
    // removes it. Cleanup runs outside the slot lock and off Update.
    if let Some(Ok(value)) = result {
        dispose(value);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;

    const GUARD: Duration = Duration::from_secs(5);

    fn until<T>(mut observe: impl FnMut() -> Option<T>) -> T {
        let cutoff = Instant::now() + GUARD;
        loop {
            if let Some(value) = observe() {
                return value;
            }
            assert!(Instant::now() < cutoff, "observation timed out");
            thread::sleep(Duration::from_millis(1));
        }
    }

    fn next(slot: &mut ConstructionSlot<u8, &'static str>) -> ConstructionPoll<u8, &'static str> {
        until(|| match slot.poll() {
            ConstructionPoll::Pending | ConstructionPoll::Draining(_) => None,
            outcome => Some(outcome),
        })
    }

    #[test]
    fn single_slot_stays_pending_and_claims_once() {
        include!("cases/construction/single_slot_stays_pending_and_claims_once.rs")
    }

    #[test]
    fn constructor_failure_is_delivered_once() {
        include!("cases/construction/constructor_failure_is_delivered_once.rs")
    }

    #[test]
    fn expiration_discards_late_value() {
        include!("cases/construction/expiration_discards_late_value.rs")
    }

    #[test]
    fn cancellation_of_published_value_disposes_once() {
        include!("cases/construction/cancellation_of_published_value_disposes_once.rs")
    }

    #[test]
    fn pending_drop_observes_executor_exit_after_disposal() {
        include!("cases/construction/pending_drop_observes_executor_exit_after_disposal.rs")
    }

    #[cfg(panic = "unwind")]
    #[test]
    fn disposer_panic_reports_aborted() {
        include!("cases/construction/disposer_panic_reports_aborted.rs")
    }
}
