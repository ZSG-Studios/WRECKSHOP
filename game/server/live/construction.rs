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
        let (entered, observed) = mpsc::channel();
        let (release, gate) = mpsc::channel();
        let mut slot = ConstructionSlot::new().unwrap();
        slot.start(
            Instant::now() + GUARD,
            move || {
                entered.send(()).unwrap();
                gate.recv_timeout(GUARD).unwrap();
                Ok(27)
            },
            |_| panic!("claimed value was also disposed"),
        )
        .unwrap();
        observed.recv_timeout(GUARD).unwrap();
        assert!(matches!(slot.poll(), ConstructionPoll::Pending));
        assert_eq!(
            slot.start(
                Instant::now() + GUARD,
                || panic!("duplicate construction"),
                |_| {}
            ),
            Err(StartError::Busy)
        );
        release.send(()).unwrap();
        assert!(matches!(
            next(&mut slot),
            ConstructionPoll::Completed(Ok(27))
        ));
        assert!(matches!(slot.poll(), ConstructionPoll::Idle));
        let exit = slot.shutdown();
        assert!(until(|| exit.poll()));
    }

    #[test]
    fn constructor_failure_is_delivered_once() {
        let mut slot = ConstructionSlot::new().unwrap();
        slot.start(
            Instant::now() + GUARD,
            || Err("fake constructor failed"),
            |_| panic!("failure produced a disposable value"),
        )
        .unwrap();
        assert!(matches!(
            next(&mut slot),
            ConstructionPoll::Completed(Err("fake constructor failed"))
        ));
        assert!(matches!(slot.poll(), ConstructionPoll::Idle));
        let exit = slot.shutdown();
        assert!(until(|| exit.poll()));
    }

    #[test]
    fn expiration_discards_late_value() {
        let (entered, observed) = mpsc::channel();
        let (release, gate) = mpsc::channel();
        let (disposed, disposal) = mpsc::channel();
        let mut slot = ConstructionSlot::new().unwrap();
        assert_eq!(
            slot.start(
                Instant::now(),
                || panic!("expired constructor started"),
                |_| {}
            ),
            Err(StartError::Expired)
        );
        slot.start(
            Instant::now() + Duration::from_secs(2),
            move || {
                entered.send(()).unwrap();
                gate.recv_timeout(GUARD).unwrap();
                Ok(19)
            },
            move |value| disposed.send(value).unwrap(),
        )
        .unwrap();
        observed.recv_timeout(GUARD).unwrap();
        until(|| match slot.poll() {
            ConstructionPoll::Pending => None,
            ConstructionPoll::Draining(CancelReason::Expired) => Some(()),
            _ => panic!("constructor escaped its gate"),
        });
        assert!(matches!(disposal.try_recv(), Err(TryRecvError::Empty)));
        release.send(()).unwrap();
        assert_eq!(disposal.recv_timeout(GUARD).unwrap(), 19);
        assert!(matches!(
            next(&mut slot),
            ConstructionPoll::Cancelled(CancelReason::Expired)
        ));
        assert!(matches!(
            disposal.try_recv(),
            Err(TryRecvError::Disconnected)
        ));
        let exit = slot.shutdown();
        assert!(until(|| exit.poll()));
    }

    #[test]
    fn cancellation_of_published_value_disposes_once() {
        let (disposed, disposal) = mpsc::channel();
        let mut slot = ConstructionSlot::<u8, &'static str>::new().unwrap();
        slot.start(
            Instant::now() + GUARD,
            || Ok(31),
            move |value| disposed.send((value, thread::current().id())).unwrap(),
        )
        .unwrap();

        // See the race window without claiming the value through poll.
        let job = slot.job.as_ref().unwrap();
        until(|| {
            job.shared
                .result
                .try_lock()
                .ok()
                .and_then(|result| result.is_some().then_some(()))
        });
        slot.cancel();
        let (value, disposer) = disposal.recv_timeout(GUARD).unwrap();
        assert_eq!(value, 31);
        assert_ne!(disposer, thread::current().id());
        assert!(matches!(
            next(&mut slot),
            ConstructionPoll::Cancelled(CancelReason::Stopped)
        ));
        assert!(matches!(
            disposal.try_recv(),
            Err(TryRecvError::Disconnected)
        ));
        assert!(matches!(slot.poll(), ConstructionPoll::Idle));
    }

    #[test]
    fn pending_drop_observes_executor_exit_after_disposal() {
        let (entered, observed) = mpsc::channel();
        let (release, gate) = mpsc::channel();
        let (disposing, disposal) = mpsc::channel();
        let (finish, disposal_gate) = mpsc::channel();
        let mut slot = ConstructionSlot::<u8, &'static str>::new().unwrap();
        slot.start(
            Instant::now() + GUARD,
            move || {
                entered.send(()).unwrap();
                gate.recv_timeout(GUARD).unwrap();
                Ok(44)
            },
            move |value| {
                disposing.send(value).unwrap();
                disposal_gate.recv_timeout(GUARD).unwrap();
            },
        )
        .unwrap();
        observed.recv_timeout(GUARD).unwrap();
        let exit = slot.exit_observer();
        drop(slot);
        assert_eq!(exit.poll(), None);
        release.send(()).unwrap();
        assert_eq!(disposal.recv_timeout(GUARD).unwrap(), 44);
        assert_eq!(exit.poll(), None);
        finish.send(()).unwrap();
        assert!(until(|| exit.poll()));
        assert!(matches!(
            disposal.try_recv(),
            Err(TryRecvError::Disconnected)
        ));
    }

    #[cfg(panic = "unwind")]
    #[test]
    fn disposer_panic_reports_aborted() {
        let mut slot = ConstructionSlot::<u8, &'static str>::new().unwrap();
        slot.start(
            Instant::now() + GUARD,
            || Ok(1),
            |_| panic!("fake disposer panicked"),
        )
        .unwrap();
        let job = slot.job.as_ref().unwrap();
        until(|| {
            job.shared
                .result
                .try_lock()
                .ok()
                .and_then(|result| result.is_some().then_some(()))
        });
        slot.cancel();
        assert!(matches!(next(&mut slot), ConstructionPoll::Aborted));
        let exit = slot.shutdown();
        assert!(!until(|| exit.poll()));
    }
}
