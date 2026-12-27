pub mod rendering;

use bevy::prelude::*;
use lightyear::prelude::client::ClientPlugins;

pub fn networking(app: &mut App) {
    app.add_plugins(ClientPlugins::default());
}
