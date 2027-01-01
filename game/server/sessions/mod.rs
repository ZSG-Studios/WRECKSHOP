use bevy::prelude::*;
#[cfg(feature = "server")]
use lightyear::prelude::server::ServerPlugins;

#[cfg(feature = "server")]
pub fn networking(app: &mut App) {
    app.add_plugins(ServerPlugins {
        tick_duration: crate::shared::networking::TICK_DURATION,
    })
    .add_systems(Last, unjoined::close);
}

#[derive(States, Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub enum SessionState {
    #[default]
    Idle,
    Open,
    Closed,
}

/// The root of the running session. Give every entity a session owns
/// `DespawnOnExit(SessionState::Open)`, as the root has.
#[derive(Component)]
pub struct Session;

/// Needs Bevy's `StatesPlugin`.
pub fn lifecycle(app: &mut App) {
    app.init_state::<SessionState>()
        .add_systems(OnEnter(SessionState::Open), spawn_session);
}

fn spawn_session(mut commands: Commands) {
    commands.spawn((Session, DespawnOnExit(SessionState::Open)));
}

#[cfg(feature = "server")]
pub(crate) mod profiles;
#[cfg(feature = "server")]
pub(super) mod presentation;
#[cfg(feature = "server")]
pub(super) mod stop;
#[cfg(feature = "server")]
mod unjoined;
