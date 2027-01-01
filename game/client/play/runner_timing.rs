use std::time::Instant;

use bevy::{prelude::*, winit::WinitUpdateObservation};

/// Always in the local process's Instant domain. A return is labeled by its
/// own update ordinal, which may differ from the current callback's ordinal.
#[derive(Clone, Copy)]
pub(in crate::client) struct RunnerMarks {
    pub ordinal: Option<u64>,
    pub redraw_entered: Option<Instant>,
    pub redraw_primary: Option<bool>,
    pub update_entered: Option<Instant>,
    pub returned: Option<(u64, Instant)>,
}

/// Only the latest app sample is retained here. A renderer diagnostic may
/// copy it into its existing bounded collection using both native frame keys.
#[derive(Default, Resource)]
pub(in crate::client) struct RunnerTiming {
    latest: Option<(u32, u64, RunnerMarks)>,
}

impl RunnerTiming {
    pub(super) fn observe(
        &mut self,
        bevy: u32,
        pf1: u64,
        runner: Option<&WinitUpdateObservation>,
        primary: Option<Entity>,
    ) {
        self.latest = runner.filter(|sample| sample.ordinal != 0).map(|sample| {
            let redraw = sample.redraw.filter(|(_, stamp)| {
                sample.entered.is_some_and(|entered| *stamp <= entered)
            });
            (
                bevy,
                pf1,
                RunnerMarks {
                    ordinal: sample.entered.map(|_| sample.ordinal),
                    redraw_entered: redraw.map(|(_, stamp)| stamp),
                    redraw_primary: redraw.zip(primary).map(|((window, _), primary)| window == primary),
                    update_entered: sample.entered,
                    returned: sample.returned.filter(|(ordinal, stamp)| {
                        *ordinal != 0
                            && *ordinal < sample.ordinal
                            && sample.entered.is_some_and(|entered| *stamp <= entered)
                    }),
                },
            )
        });
    }

    pub(in crate::client) fn for_frame(&self, bevy: u32, pf1: u64) -> Option<RunnerMarks> {
        self.latest
            .filter(|(observed_bevy, observed_pf1, _)| *observed_bevy == bevy && *observed_pf1 == pf1)
            .map(|(_, _, marks)| marks)
    }
}
