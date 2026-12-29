//! Optional restoration timing; the existing recorder owns all output and phases.
pub(in crate::server) use super::observations::RestorationPhase;
use super::observations::Sink;
use crate::runtime::supervisor::BootTrace;
use bevy::{ecs::system::SystemParam, prelude::*};
use std::time::Instant;

#[derive(SystemParam)]
pub(in crate::server) struct RestorationDiagnostics<'w> {
    sink: Option<ResMut<'w, Sink>>,
}
impl RestorationDiagnostics<'_> {
    pub(in crate::server) fn trace(&mut self, attempt: u64) -> Option<BootTrace> {
        #[cfg(debug_assertions)]
        {
            self.sink.as_mut()?.boot_trace(attempt)
        }
        #[cfg(not(debug_assertions))]
        {
            let _ = attempt;
            None
        }
    }
    pub(in crate::server) fn observe(
        &mut self,
        attempt: u64,
        at: Instant,
        tick: Option<u64>,
        phase: RestorationPhase,
        success: Option<bool>,
    ) {
        #[cfg(debug_assertions)]
        if let Some(sink) = self.sink.as_mut() {
            sink.record_restoration_observation(attempt, at, tick, phase, success);
        }
        #[cfg(not(debug_assertions))]
        let _ = (attempt, at, tick, phase, success);
    }
}
pub(in crate::server) fn observe_world(
    world: &mut World,
    attempt: u64,
    at: Instant,
    tick: Option<u64>,
    phase: RestorationPhase,
    success: Option<bool>,
) {
    #[cfg(debug_assertions)]
    if let Some(mut sink) = world.get_resource_mut::<Sink>() {
        sink.record_restoration_observation(attempt, at, tick, phase, success);
    }
    #[cfg(not(debug_assertions))]
    let _ = (world, attempt, at, tick, phase, success);
}
