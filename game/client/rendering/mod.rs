use bevy::{
    prelude::*,
    render::{
        RenderPlugin,
        settings::{Backends, WgpuSettings},
    },
};

mod hud;
mod lane;
mod observation;
mod screenshot;

use super::play::ClientPresentation;

pub use lane::LaneCamera;

pub fn presentation(app: &mut App) {
    app.add_plugins(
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
    );
}

/// Installs the first-playable view in the graphical client app.
pub fn lane_presentation(app: &mut App) {
    app.init_resource::<hud::ContactFlash>()
        .add_systems(Startup, (lane::spawn, hud::spawn))
        .add_systems(
            Update,
            (hud::update_contact_flash, (lane::update, hud::update))
                .chain()
                .after(ClientPresentation),
        );
    observation::install(app);
    screenshot::install(app);
}
