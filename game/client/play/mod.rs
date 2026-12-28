use crate::shared::networking::{ConfirmedState, TICK_HZ};
use bevy::prelude::*;

pub(super) mod capture;
mod input;
pub(super) mod leave;
mod session;

pub use input::Script;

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
    leave::install(app);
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
                input::dispatch,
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
