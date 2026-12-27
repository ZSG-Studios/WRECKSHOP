//! Advances the engine's epoch, so a call's deadline passes in real time.

use std::{
    io,
    sync::mpsc::{self, RecvTimeoutError, Sender},
    thread::{self, JoinHandle},
    time::Duration,
};
use wasmtime::Engine;

const TICK: Duration = Duration::from_millis(10);

/// Dropping the clock closes the channel and joins its thread.
pub(super) struct Clock {
    running: Option<(Sender<()>, JoinHandle<()>)>,
}

impl Clock {
    pub(super) fn start(engine: &Engine) -> io::Result<Self> {
        let engine = engine.weak();
        let (stop, stopped) = mpsc::channel();
        let thread = thread::Builder::new()
            .name("wreck-epoch".to_owned())
            .spawn(move || {
                while stopped.recv_timeout(TICK) == Err(RecvTimeoutError::Timeout) {
                    let Some(engine) = engine.upgrade() else {
                        break;
                    };
                    engine.increment_epoch();
                }
            })?;
        Ok(Self {
            running: Some((stop, thread)),
        })
    }
}

impl Drop for Clock {
    fn drop(&mut self) {
        if let Some((stop, thread)) = self.running.take() {
            drop(stop);
            // The thread only ticks, so a join error leaves nothing to recover.
            let _ = thread.join();
        }
    }
}
