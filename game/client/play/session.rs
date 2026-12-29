use super::{Screen, TICK_HZ, ViewState, capture::Capture, leave::Leave};
use crate::shared::networking::{ConfirmedState, ContactCue, InputOutcome, Observation};
use bevy::prelude::*;
use lightyear::prelude::client::Connected;
use std::time::Instant;

#[derive(Resource)]
pub(super) struct Session {
    pub(super) active: bool,
    pub(super) epoch: Option<u64>,
    pub(super) sequence: u64,
    pub(super) clock: Instant,
    baseline_tick: u64,
    last_cue: Option<(u64, u64)>,
    confirmed: Option<ConfirmedState>,
    from: Vec3,
    blend: f32,
    connected: bool,
}

impl Default for Session {
    fn default() -> Self {
        Self {
            active: false,
            epoch: None,
            sequence: 0,
            clock: Instant::now(),
            baseline_tick: 0,
            last_cue: None,
            confirmed: None,
            from: Vec3::ZERO,
            blend: 1.0,
            connected: false,
        }
    }
}

impl Session {
    pub(super) fn confirmed_tick(&self) -> Option<u64> {
        self.confirmed.as_ref().map(|state| state.tick)
    }

    pub(super) fn select(&mut self, view: &mut ViewState) {
        self.active = true;
        view.screen = Screen::Waiting;
        view.status = "Waiting for confirmed movement state".into();
        if let Some(state) = self.confirmed.as_ref() {
            view.screen = Screen::Movement;
            view.position_m = metres(state);
            view.confirmed = Some(*state);
            view.status = "Connected".into();
            if let Some(epoch) = self.epoch {
                self.trace_movement(epoch, state);
            }
            self.from = view.position_m;
            self.blend = 1.0;
        }
    }

    fn trace_movement(&self, epoch: u64, state: &ConfirmedState) {
        println!(
            "client_view phase=movement local_us={} epoch={epoch} tick={} body_id={}",
            self.clock.elapsed().as_micros(),
            state.tick,
            state.body_id,
        );
    }

    fn reset(&mut self, view: &mut ViewState) {
        self.epoch = None;
        self.sequence = 0;
        self.last_cue = None;
        self.confirmed = None;
        view.confirmed = None;
        view.cue_id = None;
        if self.active {
            view.screen = Screen::Waiting;
            view.status = "Disconnected. Waiting for a fresh baseline".into();
        }
    }
}

fn metres(state: &ConfirmedState) -> Vec3 {
    Vec3::from_array(state.position_mm.map(|value| value as f32 / 1000.0))
}

#[cfg(test)]
#[derive(Message)]
pub(super) struct AppliedCue(pub ContactCue);

pub(super) fn receive(
    connected: Query<(), With<Connected>>,
    leave: Res<Leave>,
    mut observations: MessageReader<Observation>,
    mut outcomes: MessageReader<InputOutcome>,
    mut cues: MessageReader<ContactCue>,
    mut session: ResMut<Session>,
    mut view: ResMut<ViewState>,
    mut capture: Option<ResMut<Capture>>,
    mut frame_marks: Option<ResMut<super::super::rendering::AppMarks>>,
    #[cfg(target_os = "windows")] mut order: Option<ResMut<super::presenter_order::PresenterOrder>>,
    #[cfg(test)] mut applied: MessageWriter<AppliedCue>,
) {
    let is_connected = !connected.is_empty();
    if session.connected && !is_connected {
        session.reset(&mut view);
        if leave.begun() {
            view.status = "Closing movement session".into();
        }
    }
    session.connected = is_connected;

    if let Some(marks) = frame_marks.as_deref_mut() {
        marks.confirmation_reader_ran();
    }
    for message in observations.read() {
        let state = &message.state;
        let seen = frame_marks.as_deref_mut().and_then(|marks| {
            marks.confirmation_observed(message.epoch, state.tick, state.body_id)
        });
        if message.baseline && session.epoch != Some(message.epoch) {
            session.epoch = Some(message.epoch);
            session.sequence = 0;
            session.baseline_tick = state.tick;
            session.last_cue = None;
            session.confirmed = None;
            view.cue_id = None;
        }
        if session.epoch != Some(message.epoch)
            || session
                .confirmed_tick()
                .is_some_and(|tick| state.tick <= tick)
        {
            continue;
        }
        let admitted = frame_marks.as_deref().and_then(|marks| {
            marks.confirmation_admitted(message.epoch, state.tick, state.body_id, seen)
        });
        println!(
            "client_observation local_us={} epoch={} tick={} body_id={} position_mm={:?} owner={:?} revision={} contacts={} baseline={}",
            session.clock.elapsed().as_micros(),
            message.epoch,
            state.tick,
            state.body_id,
            state.position_mm,
            state.owner,
            state.revision,
            state.contacts,
            message.baseline,
        );
        if session.active {
            session.from = view.position_m;
            session.blend = 0.0;
            if message.baseline || view.screen != Screen::Movement {
                view.position_m = metres(state);
                session.from = view.position_m;
                session.blend = 1.0;
                view.status = "Connected".into();
                session.trace_movement(message.epoch, state);
            }
            view.screen = Screen::Movement;
            view.confirmed = Some(*state);
        }
        session.confirmed = Some(*state);
        if let Some(marks) = frame_marks.as_deref_mut() {
            marks.confirmation_applied(admitted);
        }
        #[cfg(target_os = "windows")]
        if message.baseline
            && let Some(order) = order.as_deref_mut()
        {
            order.baseline_applied(message.epoch, *state, session.active);
        }
        if let Some(capture) = capture.as_deref_mut() {
            capture.confirmed(message.epoch, state.tick);
        }
    }

    for outcome in outcomes.read() {
        if session.epoch != Some(outcome.epoch) {
            continue;
        }
        println!(
            "client_outcome local_us={} epoch={} sequence={} settled_through={} tick={} request_id={} refusal={:?}",
            session.clock.elapsed().as_micros(),
            outcome.epoch,
            outcome.sequence,
            outcome.settled_through,
            outcome.tick,
            outcome.request_id,
            outcome.refusal,
        );
        view.status = match &outcome.refusal {
            Some(reason) => format!("Input refused: {reason}"),
            None => format!("Input acknowledged at tick {}", outcome.tick),
        };
    }

    let (Some(epoch), Some(tick)) = (session.epoch, session.confirmed_tick()) else {
        cues.clear();
        return;
    };
    for cue in cues.read() {
        if cue.tick > tick {
            continue;
        }
        let key = (cue.tick, cue.id);
        if cue.epoch != epoch
            || cue.tick <= session.baseline_tick
            || session.last_cue.is_some_and(|last| key <= last)
        {
            continue;
        }
        session.last_cue = Some(key);
        if session.active {
            view.cue_id = Some(cue.id);
            if let Some(capture) = capture.as_deref_mut() {
                capture.applied_cue();
            }
            #[cfg(test)]
            applied.write(AppliedCue(*cue));
            println!(
                "client_cue local_us={} epoch={} tick={} id={}",
                session.clock.elapsed().as_micros(),
                epoch,
                cue.tick,
                cue.id,
            );
        }
    }
}

pub(super) fn interpolate(
    time: Res<Time<Real>>,
    mut session: ResMut<Session>,
    mut view: ResMut<ViewState>,
) {
    // A settled pose was already written by the baseline or the final blend.
    if session.blend == 1.0 {
        return;
    }
    let Some(target) = view.confirmed.as_ref().map(metres) else {
        return;
    };
    session.blend = (session.blend + time.delta_secs() * TICK_HZ as f32).min(1.0);
    view.position_m = session.from.lerp(target, session.blend);
}

/// The display pose is sampled after interpolation, at the independently
/// reported confirmed tick. It is never the authoritative position verdict.
pub(super) fn trace_pose(
    session: Res<Session>,
    view: Res<ViewState>,
    mut last: Local<Option<(u64, u64)>>,
) {
    let (Some(epoch), Some(confirmed)) = (session.epoch, view.confirmed.as_ref()) else {
        *last = None;
        return;
    };
    let key = (epoch, confirmed.tick);
    if *last == Some(key) {
        return;
    }
    *last = Some(key);
    println!(
        "client_pose local_us={} epoch={} tick={} body_id={} position_m={:?}",
        session.clock.elapsed().as_micros(),
        epoch,
        confirmed.tick,
        confirmed.body_id,
        view.position_m.to_array(),
    );
}
