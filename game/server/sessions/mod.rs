use bevy::prelude::*;
use lightyear::prelude::server::ServerPlugins;

pub fn networking(app: &mut App) {
    app.add_plugins(ServerPlugins::default());
}
