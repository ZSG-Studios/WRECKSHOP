use bevy::{ecs::message::MessageRegistry, prelude::*};
use bevy_rapier2d::prelude as physics2d;
use bevy_rapier3d::prelude as physics3d;

pub mod lane;

pub fn register(app: &mut App) {
    // Preserve the default schedule used by blank startup.
    app.add_plugins((
        physics2d::RapierPhysicsPlugin::<physics2d::NoUserData>::default(),
        physics3d::RapierPhysicsPlugin::<physics3d::NoUserData>::default(),
    ));
    register_message_cleanup(app);
}

fn register_message_cleanup(app: &mut App) {
    // Rapier inserts these resources before returning from plugin registration.
    // App::add_message skips existing buffers, so register them directly.
    let world = app.world_mut();
    MessageRegistry::register_message::<physics2d::CollisionEvent>(world);
    MessageRegistry::register_message::<physics2d::ContactForceEvent>(world);
    MessageRegistry::register_message::<physics2d::MassModifiedMessage>(world);
    MessageRegistry::register_message::<physics3d::CollisionEvent>(world);
    MessageRegistry::register_message::<physics3d::ContactForceEvent>(world);
    MessageRegistry::register_message::<physics3d::MassModifiedMessage>(world);
}
