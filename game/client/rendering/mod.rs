use bevy::{
    log::{DEFAULT_FILTER, LogPlugin},
    prelude::*,
    render::{
        RenderPlugin,
        settings::{Backends, VulkanSwapchainKind, WgpuSettings},
    },
    winit::WinitSettings,
};

mod frame_control;
mod frame_probe;
mod frame_writer;
mod hud;
mod lane;
#[cfg(all(windows, debug_assertions))]
mod late_frames;
mod observation;
mod screenshot;

use super::play::ClientPresentation;

pub(in crate::client) use frame_probe::AppMarks;
pub(super) use frame_writer::FrameCaptureDrain;
pub use lane::LaneCamera;

pub fn presentation(app: &mut App) {
    configure_presentation(app, false);
}

/// Select only for the supervised debug Movement frame-control client.
pub(super) fn frame_control_presentation(app: &mut App) {
    let armed = cfg!(debug_assertions)
        && std::env::var("WRECKSHOP_FRAME_CONTROL").is_ok_and(|value| value == "1")
        && std::env::var_os("WRECKSHOP_FRAME_DIR").is_some()
        && std::env::var_os("WRECKSHOP_CLIENT_CAPTURE").is_some();
    #[cfg(all(windows, debug_assertions))]
    if armed {
        app.insert_resource(late_frames::Armed);
    }
    configure_presentation(app, armed);
}

fn configure_presentation(app: &mut App, frame_control: bool) {
    let window = Window {
        title: "WRECKSHOP".into(),
        ..default()
    };
    if frame_control {
        // Default Fifo paces frames. Unpaced, the 360-extraction search can end
        // before the readback warm-up does.
        println!("client_frame_control_profile requested=Fifo scope=debug-functional");
    }
    let mut render_settings = WgpuSettings {
        backends: Some(Backends::VULKAN),
        ..default()
    };
    if frame_control && cfg!(target_os = "windows") {
        if std::env::var_os("WGPU_VULKAN_SWAPCHAIN_KIND").is_none() {
            render_settings.vulkan_swapchain_kind = VulkanSwapchainKind::Native;
            println!("client_frame_control_swapchain configured=Native source=diagnostic");
        } else {
            println!("client_frame_control_swapchain source=user-override");
        }
    }
    let plugins = DefaultPlugins
        .set(WindowPlugin {
            primary_window: Some(window),
            ..default()
        })
        .set(RenderPlugin {
            render_creation: render_settings.into(),
            ..default()
        });
    let plugins = if frame_control {
        // wgpu records the mode Bevy resolved from the primary surface capabilities.
        plugins.set(LogPlugin {
            filter: format!(
                "{DEFAULT_FILTER}wgpu_core::instance=debug,wgpu_hal::vulkan::swapchain::dxgi=debug"
            ),
            ..default()
        })
    } else {
        plugins
    };
    app.add_plugins(plugins);
    if frame_control {
        app.insert_resource(WinitSettings::continuous());
    }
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
