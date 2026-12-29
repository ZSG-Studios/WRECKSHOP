use bevy::prelude::*;
use lightyear::prelude::{
    AppChannelExt, AppComponentExt, AppMessageExt, ChannelMode, ChannelSettings, NetworkDirection,
};
use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
pub enum Action {
    Take,
    Release,
    Move(i8),
}

/// Action identity is local to the connection epoch. The wire carries no actor.
#[derive(Message, Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
pub struct InputIntent {
    pub epoch: u64,
    pub sequence: u64,
    pub target_tick: u64,
    pub action: Action,
}

/// Transport metadata for admission only. Never an authoritative command.
#[derive(Message, Clone, Copy, Debug)]
pub struct ReceivedInput {
    pub peer: Entity,
    pub input: InputIntent,
    pub reliable: bool,
}

/// Supplied by the session owner after admission and removed on retirement.
#[derive(Component, Clone, Copy, Debug)]
pub struct Audience {
    pub epoch: u64,
}

#[derive(Component, Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
pub struct ConfirmedState {
    pub tick: u64,
    pub body_id: u64,
    pub position_mm: [i32; 3],
    pub owner: Option<u64>,
    pub revision: u64,
    pub contacts: u32,
}

#[derive(Message, Clone, Copy, Debug)]
pub struct PublishState {
    pub peer: Entity,
    pub epoch: u64,
    pub state: ConfirmedState,
}

#[derive(Message, Clone, Copy, Debug, Eq, PartialEq)]
pub struct Observation {
    pub epoch: u64,
    pub state: ConfirmedState,
    pub baseline: bool,
}

#[derive(Resource, Default)]
pub struct LastConfirmed(pub Option<Observation>);

#[derive(Message, Clone, Debug, Eq, PartialEq, Serialize, Deserialize)]
pub struct InputOutcome {
    pub epoch: u64,
    pub sequence: u64,
    pub settled_through: u64,
    pub tick: u64,
    pub request_id: u64,
    pub refusal: Option<String>,
}

#[derive(Message, Clone, Debug)]
pub struct PublishOutcome {
    pub peer: Entity,
    pub outcome: InputOutcome,
}

#[derive(Message, Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
pub struct ContactCue {
    pub epoch: u64,
    pub tick: u64,
    pub id: u64,
}

#[derive(Message, Clone, Copy, Debug)]
pub struct PublishCue {
    pub peer: Entity,
    pub cue: ContactCue,
}

pub(super) struct Motion;
pub(super) struct Control;
pub(super) struct Updates;

// Replicon delivers the immutable join point. The ordered journal preserves
// every subsequent committed tick, even across several steps in one frame.
#[derive(Component, Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub(super) struct Baseline {
    pub epoch: u64,
    pub state: ConfirmedState,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub(super) enum UpdateRecord {
    State { epoch: u64, state: ConfirmedState },
    Outcome(InputOutcome),
    Cue(ContactCue),
}

pub(super) fn register(app: &mut App) {
    register_with_input::<InputIntent>(app);
}

pub(super) fn register_with_input<
    M: Serialize + serde::de::DeserializeOwned + Send + Sync + 'static,
>(
    app: &mut App,
) {
    use NetworkDirection::{ClientToServer, ServerToClient};
    let ordered = || ChannelSettings {
        mode: ChannelMode::OrderedReliable(default()),
        ..default()
    };
    app.add_channel::<Motion>(ChannelSettings {
        mode: ChannelMode::UnorderedUnreliable,
        ..default()
    })
    .add_direction(ClientToServer);
    app.add_channel::<Control>(ordered())
        .add_direction(ClientToServer);
    app.add_channel::<Updates>(ordered())
        .add_direction(ServerToClient);
    app.register_message::<M>().add_direction(ClientToServer);
    app.register_message::<UpdateRecord>()
        .add_direction(ServerToClient);
    app.register_message::<super::version::Announcement>()
        .add_direction(ClientToServer);
    app.component::<Baseline>().replicate();
    app.component::<ConfirmedState>().replicate();
    #[cfg(feature = "server")]
    app.add_message::<super::ReceivedVersion>()
        .add_message::<ReceivedInput>()
        .add_message::<PublishState>()
        .add_message::<PublishCue>()
        .add_message::<PublishOutcome>();
    #[cfg(feature = "client")]
    app.add_message::<InputIntent>()
        .add_message::<Observation>()
        .add_message::<ContactCue>()
        .add_message::<InputOutcome>()
        .init_resource::<LastConfirmed>();
}
