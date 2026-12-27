use bevy::prelude::*;

pub fn register(app: &mut App) {
    app.add_plugins((
        crate::client::networking,
        crate::server::sessions::networking,
    ));
}
