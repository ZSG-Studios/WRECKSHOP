use bevy::{
    prelude::*,
    render::{
        RenderPlugin,
        settings::{Backends, WgpuSettings},
    },
};
use bevy_rapier2d::prelude as physics2d;
use bevy_rapier3d::prelude as physics3d;
use lightyear::prelude::{client::ClientPlugins, server::ServerPlugins};

fn simulation(app: &mut App) {
    // Register both dimensions. A game mode chooses which bodies to spawn.
    app.add_plugins((
        physics2d::RapierPhysicsPlugin::<physics2d::NoUserData>::default(),
        physics3d::RapierPhysicsPlugin::<physics3d::NoUserData>::default(),
        ClientPlugins::default(),
        ServerPlugins::default(),
    ));
}

fn main() {
    App::new()
        .add_plugins(
            DefaultPlugins
                .set(WindowPlugin {
                    primary_window: Some(Window {
                        title: "WRECKSHOP".into(),
                        ..default()
                    }),
                    ..default()
                })
                .set(RenderPlugin {
                    render_creation: WgpuSettings {
                        backends: Some(Backends::VULKAN),
                        ..default()
                    }
                    .into(),
                    ..default()
                }),
        )
        .add_plugins(simulation)
        .run();
}

#[cfg(test)]
mod tests {
    use super::*;
    use bevy::state::app::StatesPlugin;

    #[test]
    fn physics_and_network_plugins_update_without_a_window_or_connection() {
        let mut app = App::new();
        app.add_plugins((MinimalPlugins, TransformPlugin, StatesPlugin, simulation));
        app.finish();
        app.cleanup();
        app.update();
        app.update();

        let world = app.world_mut();
        let mut contexts_2d = world.query::<&physics2d::DefaultRapierContext>();
        let mut contexts_3d = world.query::<&physics3d::DefaultRapierContext>();
        assert_eq!(contexts_2d.iter(world).count(), 1);
        assert_eq!(contexts_3d.iter(world).count(), 1);
    }
}
