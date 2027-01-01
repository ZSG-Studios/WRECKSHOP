#[cfg(all(windows, debug_assertions))]
mod peer_observation;
use crate::shared::networking::{ConfirmedState, TICK_HZ};
use bevy::{ecs::system::ScheduleSystem, prelude::*};

pub(super) mod capture;
mod clock;
mod input;
pub(super) mod leave;
#[cfg(target_os = "windows")]
pub(crate) mod presenter_order;
mod runner_timing;
mod session;

pub(in crate::client) use runner_timing::{RunnerMarks, RunnerTiming};

pub use input::Script;

#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(crate) use input::TrialFormation;

pub(super) use capture::FrameControlSampleSet;

/// App-side observations for the opt-in renderer control.
#[derive(Resource, Clone, Copy)]
pub(in crate::client) struct FrameControlSample {
    pub bevy_frame: u32,
    pub pf1_frame: u64,
    pub fixed_visits: u64,
    pub applied_samples: u64,
    pub applied_cues: u64,
    pub epoch: Option<u64>,
    pub confirmed: Option<ConfirmedState>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Screen {
    #[default]
    Blank,
    Waiting,
    Movement,
}

#[derive(Resource)]
pub struct ViewState {
    pub screen: Screen,
    pub position_m: Vec3,
    pub confirmed: Option<ConfirmedState>,
    pub cue_id: Option<u64>,
    pub camera_yaw: f32,
    pub camera_pitch: f32,
    pub camera_distance: f32,
    pub status: String,
}

impl Default for ViewState {
    fn default() -> Self {
        Self {
            screen: Screen::Blank,
            position_m: Vec3::ZERO,
            confirmed: None,
            cue_id: None,
            camera_yaw: 0.0,
            camera_pitch: 0.6,
            camera_distance: 12.0,
            status: "Blank experience".into(),
        }
    }
}

#[derive(Message, Clone, Copy, Debug)]
pub enum ViewAction {
    Begin,
    Quit,
    Take,
    Release,
    Move(i8),
    Orbit { yaw: f32, pitch: f32 },
    Zoom(f32),
}

#[derive(SystemSet, Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct ClientPresentation;

pub fn install(app: &mut App, movement_available: bool, supervised: bool, script: Option<Script>) {
    install_with_dispatch(app, movement_available, supervised, script, input::dispatch);
}

/// Install the selected local message stream instead of the ordinary writer.
/// Its matching reader borrows the source in this resource.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
pub(super) fn install_trial(app: &mut App, script: Option<Script>, segment_tick: u64) {
    app.add_message::<crate::shared::trial::TrialRequest>()
        .insert_resource(TrialFormation::new(segment_tick, script.is_some()));
    install_with_dispatch(app, true, true, script, input::dispatch_trial);
}

fn install_with_dispatch<M>(
    app: &mut App,
    movement_available: bool,
    supervised: bool,
    script: Option<Script>,
    dispatch: impl IntoScheduleConfigs<ScheduleSystem, M>,
) {
    leave::install(app);
    #[cfg(test)]
    app.add_message::<session::AppliedCue>();
    app.init_resource::<ViewState>()
        .init_resource::<session::Session>()
        .insert_resource(input::Controls::new(movement_available, supervised, script))
        .add_message::<ViewAction>()
        .add_systems(
            Update,
            (
                session::receive,
                input::collect,
                leave::request,
                dispatch.into_configs(),
                session::interpolate,
                session::trace_pose,
            )
                .chain()
                .in_set(ClientPresentation),
        );
}

/// Record a gameplay intent that the networking sender actually queued.
/// Call after the send operation, with resend=true only for an older entry.
/// This records queue submission, not datagram delivery or authority acceptance.
pub(crate) fn trace_transport_queue(input: crate::shared::networking::InputIntent, resend: bool) {
    println!(
        "client_transport_queue epoch={} sequence={} target_tick={} action={:?} resend={resend}",
        input.epoch, input.sequence, input.target_tick, input.action,
    );
}
