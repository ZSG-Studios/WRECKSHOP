use super::{capture::Capture, session::Session};
use crate::shared::diagnostics::CaptureIdentity;
use bevy::{app::MainScheduleOrder, ecs::schedule::ScheduleLabel, prelude::*};
use lightyear::prelude::{
    LocalTimelineShift, LocalTimelineSync, PredictionWindowWait, SyncSystems,
};
use std::{fs::OpenOptions, io::BufWriter, path::PathBuf};

const EVENT_LIMIT: usize = 8_192;

#[derive(ScheduleLabel, Debug, Clone, Copy, PartialEq, Eq, Hash)]
struct ObserveAppliedClock;

struct SamplePoint {
    frame: u64,
    elapsed_ns: u64,
    epoch: Option<u64>,
    confirmed_tick: Option<u64>,
}

enum ClockEvent {
    Shift {
        point: SamplePoint,
        delta: i32,
        reason: &'static str,
    },
    Speed {
        point: SamplePoint,
        from: f32,
        to: f32,
        reason: &'static str,
    },
}

struct ClockReport {
    schema_version: u32,
    events: Vec<ClockEvent>,
    omitted_events: usize,
}

pub(super) struct ClockTrace {
    path: PathBuf,
    identity: CaptureIdentity,
    report: ClockReport,
    synced_before: Option<bool>,
    previous_speed: f32,
}

impl ClockTrace {
    pub(super) fn new(
        capture_path: PathBuf,
        identity: CaptureIdentity,
        baseline_speed: f32,
    ) -> Self {
        let mut name = capture_path.into_os_string();
        name.push(".clock.tsv");
        Self {
            path: name.into(),
            identity,
            report: ClockReport {
                schema_version: 1,
                events: Vec::with_capacity(EVENT_LIMIT),
                omitted_events: 0,
            },
            synced_before: None,
            previous_speed: baseline_speed,
        }
    }

    fn push(&mut self, event: ClockEvent) {
        if self.report.events.len() == EVENT_LIMIT {
            self.report.omitted_events = self.report.omitted_events.saturating_add(1);
        } else {
            self.report.events.push(event);
        }
    }

    pub(super) fn finish(self) -> std::io::Result<()> {
        use std::io::Write;
        let file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(self.path)?;
        let mut writer = BufWriter::new(file);
        writeln!(
            writer,
            "clock_trace\t{}\t{}\t{}\t{}\tomitted_events\t{}",
            self.report.schema_version,
            self.identity.run_id,
            self.identity.session_id,
            self.identity.process,
            self.report.omitted_events
        )?;
        let written = self.report.events.len();
        for event in self.report.events {
            let (kind, point, change, reason) = match event {
                ClockEvent::Shift {
                    point,
                    delta,
                    reason,
                } => ("shift", point, delta.to_string(), reason),
                ClockEvent::Speed {
                    point,
                    from,
                    to,
                    reason,
                } => ("speed", point, format!("{from}\t{to}"), reason),
            };
            let epoch = point
                .epoch
                .map_or_else(|| "unavailable".into(), |value| value.to_string());
            let confirmed_tick = point
                .confirmed_tick
                .map_or_else(|| "unavailable".into(), |value| value.to_string());
            writeln!(
                writer,
                "{kind}\t{}\t{}\t{epoch}\t{confirmed_tick}\t{reason}\t{change}",
                point.frame, point.elapsed_ns
            )?;
        }
        writeln!(writer, "end\t{written}")?;
        writer.flush()
    }
}

pub(super) fn install(app: &mut App) {
    app.init_schedule(ObserveAppliedClock)
        .add_observer(record_shift)
        .add_systems(PostUpdate, sample_before_sync.before(SyncSystems::Sync))
        .add_systems(ObserveAppliedClock, record_speed);
    app.world_mut()
        .resource_mut::<MainScheduleOrder>()
        .insert_after(Last, ObserveAppliedClock);
}

fn sample_before_sync(mut capture: ResMut<Capture>, sync: Res<LocalTimelineSync>) {
    if let Some(trace) = capture.clock_trace() {
        trace.synced_before = Some(sync.is_synced());
    }
}

fn record_shift(
    shift: On<LocalTimelineShift>,
    mut capture: ResMut<Capture>,
    session: Res<Session>,
) {
    let Some(point) = sample_point(&capture, &session) else {
        return;
    };
    if let Some(trace) = capture.clock_trace() {
        // The public event carries a delta only. The pre-sync sample identifies
        // the stock client stage, without inferring the controller's error.
        let reason = match trace.synced_before {
            Some(false) => "initial_sync",
            Some(true) => "resync",
            None => "unavailable",
        };
        trace.push(ClockEvent::Shift {
            point,
            delta: shift.delta,
            reason,
        });
    }
}

fn record_speed(
    time: Res<Time<Virtual>>,
    sync: Res<LocalTimelineSync>,
    wait: Res<PredictionWindowWait>,
    mut capture: ResMut<Capture>,
    session: Res<Session>,
) {
    let Some(trace) = capture.clock_trace() else {
        return;
    };
    trace.synced_before = None;
    let next = time.relative_speed();
    let from = std::mem::replace(&mut trace.previous_speed, next);
    if next == from {
        return;
    }
    let reason = if !sync.is_synced() && next == 1.0 {
        "not_synchronized"
    } else if next == 0.0 && wait.is_waiting() {
        "prediction_window_wait"
    } else if next == sync.relative_speed() {
        "sync_controller"
    } else {
        "unavailable"
    };
    let Some((frame, elapsed_ns)) = capture.clock_sample() else {
        return;
    };
    let Some(trace) = capture.clock_trace() else {
        return;
    };
    trace.push(ClockEvent::Speed {
        point: SamplePoint {
            frame,
            elapsed_ns,
            epoch: session.epoch,
            confirmed_tick: session.confirmed_tick(),
        },
        from,
        to: next,
        reason,
    });
}

fn sample_point(capture: &Capture, session: &Session) -> Option<SamplePoint> {
    let (frame, elapsed_ns) = capture.clock_sample()?;
    Some(SamplePoint {
        frame,
        elapsed_ns,
        epoch: session.epoch,
        confirmed_tick: session.confirmed_tick(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shared::networking::{
        Action, ConfirmedState, ContactCue, InputIntent, InputOutcome, Observation,
    };
    use bevy::{
        state::app::StatesPlugin,
        time::{TimePlugin, TimeUpdateStrategy},
        window::{RequestRedraw, WindowCloseRequested},
    };
    use lightyear::prelude::LocalTimeline;
    use std::time::Duration;

    #[test]
    fn local_timeline_shift_preserves_input_cue_and_next_confirmation() {
        let mut app = App::new();
        app.add_plugins((TimePlugin, StatesPlugin));
        crate::client::networking(&mut app);
        super::super::install(&mut app, true, false, None);
        app.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO))
            .init_resource::<ButtonInput<KeyCode>>()
            .add_message::<WindowCloseRequested>()
            .add_message::<RequestRedraw>()
            .add_message::<InputIntent>()
            .add_message::<InputOutcome>()
            .add_message::<Observation>()
            .add_message::<ContactCue>();
        app.finish();
        app.cleanup();

        let baseline = ConfirmedState {
            tick: 100,
            body_id: 1,
            position_mm: [-100, 0, 0],
            owner: Some(7),
            revision: 1,
            contacts: 0,
        };
        let next = ConfirmedState {
            tick: 101,
            position_mm: [-90, 0, 0],
            revision: 2,
            contacts: 1,
            ..baseline
        };
        let final_state = ConfirmedState { tick: 102, ..next };
        offer(&mut app, super::super::ViewAction::Begin);
        confirm(&mut app, baseline, true);
        app.update();

        let cue = ContactCue {
            epoch: 8,
            tick: 101,
            id: 12,
        };
        confirm(&mut app, next, false);
        app.world_mut()
            .resource_mut::<Messages<ContactCue>>()
            .write(cue);
        offer(&mut app, super::super::ViewAction::Move(1));
        app.update();
        let issued: Vec<_> = app
            .world_mut()
            .resource_mut::<Messages<InputIntent>>()
            .drain()
            .collect();
        assert_eq!(
            issued,
            [InputIntent {
                epoch: 8,
                sequence: 1,
                target_tick: 107,
                action: Action::Move(1)
            }]
        );
        let applied: Vec<_> = app
            .world_mut()
            .resource_mut::<Messages<super::super::session::AppliedCue>>()
            .drain()
            .map(|event| event.0)
            .collect();
        assert_eq!(applied, [cue]);

        let before = app.world().resource::<LocalTimeline>().tick().0;
        app.world_mut().trigger(LocalTimelineShift { delta: 3 });
        assert_eq!(app.world().resource::<LocalTimeline>().tick().0, before + 3);

        confirm(&mut app, next, false);
        app.world_mut()
            .resource_mut::<Messages<ContactCue>>()
            .write(cue);
        offer(&mut app, super::super::ViewAction::Move(1));
        app.update();
        assert!(
            app.world_mut()
                .resource_mut::<Messages<InputIntent>>()
                .drain()
                .next()
                .is_none()
        );
        assert!(
            app.world_mut()
                .resource_mut::<Messages<super::super::session::AppliedCue>>()
                .drain()
                .next()
                .is_none()
        );

        confirm(&mut app, final_state, false);
        app.update();
        let view = app.world().resource::<super::super::ViewState>();
        assert_eq!(view.confirmed, Some(final_state));
        assert_eq!(view.cue_id, Some(cue.id));
        assert_eq!(app.world().resource::<Session>().sequence, 1);
    }

    fn offer(app: &mut App, command: super::super::ViewAction) {
        app.world_mut()
            .resource_mut::<Messages<super::super::ViewAction>>()
            .write(command);
    }

    fn confirm(app: &mut App, state: ConfirmedState, baseline: bool) {
        app.world_mut()
            .resource_mut::<Messages<Observation>>()
            .write(Observation {
                epoch: 8,
                state,
                baseline,
            });
    }
}
