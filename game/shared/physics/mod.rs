use bevy::prelude::*;
use bevy_rapier2d::prelude as physics2d;
use bevy_rapier3d::prelude as physics3d;

pub fn register(app: &mut App) {
    // Register both dimensions. A game mode chooses which bodies to spawn.
    app.add_plugins((
        physics2d::RapierPhysicsPlugin::<physics2d::NoUserData>::default(),
        physics3d::RapierPhysicsPlugin::<physics3d::NoUserData>::default(),
    ));
}
