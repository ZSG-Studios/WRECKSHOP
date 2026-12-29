//! Existing fixture-data lifetime, mechanically factored; no operational interface.
#![cfg(all(windows, debug_assertions, feature = "server"))]
use std::{
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
    },
    thread::{self, JoinHandle},
};
pub(in crate::runtime::launch) struct FixtureIoOwner {
    cancel: Arc<AtomicBool>,
    join: Option<JoinHandle<Result<(), String>>>,
}
impl FixtureIoOwner {
    /// Private launch-subtree reuse of the original one-worker mechanism.
    pub(in crate::runtime::launch) fn start(
        work: impl FnOnce(Arc<AtomicBool>) -> Result<(), String> + Send + 'static,
        unavailable: &'static str,
    ) -> Result<Self, String> {
        let cancel = Arc::new(AtomicBool::new(false));
        let c = cancel.clone();
        let join = thread::Builder::new()
            .name("game-fixture-data".into())
            .spawn(move || work(c))
            .map_err(|_| unavailable.to_owned())?;
        Ok(Self {
            cancel,
            join: Some(join),
        })
    }
    pub(in crate::runtime::launch) fn close(&mut self) -> Result<(), String> {
        self.cancel.store(true, Ordering::Release);
        if let Some(join) = self.join.take() {
            join.join()
                .map_err(|_| "selected data worker did not close")?
        } else {
            Ok(())
        }
    }
}
impl Drop for FixtureIoOwner {
    fn drop(&mut self) {
        let _ = self.close();
    }
}
