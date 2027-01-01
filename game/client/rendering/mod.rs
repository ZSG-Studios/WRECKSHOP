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
#[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
mod steady_window;

use super::play::ClientPresentation;

pub(in crate::client) use frame_probe::AppMarks;
pub(super) use frame_writer::FrameCaptureDrain;
pub use lane::LaneCamera;
#[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
pub(crate) use steady_window::{MeasuredPrimaryWorkArea, SteadyRole};

pub fn presentation(app: &mut App) {
    configure_presentation(app, false, default_window());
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
    configure_presentation(app, armed, default_window());
}

/// Apply layout before Winit creates either original EarlyMovement window.
#[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
pub(super) fn place_paired_primary(mut app: App, role: Option<SteadyRole>) -> App {
    use super::steady_projection::measure_selected_primary_projection;
    let Some(role) = role else {
        return app;
    };
    let role_name = match role {
        SteadyRole::A => "A",
        SteadyRole::B => "B",
    };
    let result = measure_selected_primary_projection().and_then(|work| {
        let world = app.world_mut();
        let mut primary = world.query_filtered::<
            (&mut Window, Has<bevy::window::RawHandleWrapper>),
            With<bevy::window::PrimaryWindow>,
        >();
        let Ok((mut descriptor, false)) = primary.single_mut(world) else {
            return Err("Paired primary descriptor is missing, ambiguous or already native");
        };
        apply_paired_initial_layout(&mut descriptor, role, work)?;
        Ok(work)
    });
    match result {
        Ok(work) => println!(
            "client_paired_initial_layout role={role_name} outcome=applied work={},{},{},{} dpi={}",
            work.left, work.top, work.right, work.bottom, work.dpi,
        ),
        Err(reason) => println!(
            "client_paired_initial_layout role={role_name} outcome=unavailable reason={reason}"
        ),
    }
    app
}

#[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
fn apply_paired_initial_layout(
    window: &mut Window,
    role: SteadyRole,
    work: MeasuredPrimaryWorkArea,
) -> Result<(), &'static str> {
    use super::steady_projection::{HEIGHT, WIDTH};
    use bevy::window::{WindowMode, WindowPosition};
    if window.mode != WindowMode::Windowed
        || (window.physical_width(), window.physical_height()) != (WIDTH, HEIGHT)
        || window.resolution.scale_factor_override().is_some()
    {
        return Err("Paired client has no eligible ordinary window descriptor");
    }
    let (position, decorations) = steady_window::initial_position(role, work)?;
    window.position = WindowPosition::At(position);
    window.decorations = decorations;
    Ok(())
}

/// Only the selected Windows Steady client may call this before window creation.
/// The owning launch path must refuse if its independent projection is absent.
#[cfg(all(windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
pub(super) fn steady_presentation(
    app: &mut App,
    placement: super::initial_window::InitialWindow,
) -> Result<(), &'static str> {
    // WindowPlugin creates the ECS descriptor during build. Winit creates the
    // native window on resume, after this selected owner validates DPI and fit.
    configure_presentation(app, false, default_window());
    let work = steady_window::verify_current_projection(placement.work)?;
    let window = steady_window::window(placement.role, work)?;
    let bevy::window::WindowPosition::At(expected) = window.position else {
        return Err("Selected Steady initial position unavailable");
    };
    let outer = if window.decorations {
        [placement.work.decorated_outer_width, placement.work.decorated_outer_height]
    } else {
        [1280, 720]
    };
    let world = app.world_mut();
    let mut primary = world.query_filtered::<
        (&mut Window, Has<bevy::window::RawHandleWrapper>),
        With<bevy::window::PrimaryWindow>,
    >();
    let Ok((mut descriptor, false)) = primary.single_mut(world) else {
        return Err("Selected Steady primary descriptor is missing, ambiguous or already native");
    };
    *descriptor = window;
    placement.install_observation(app, expected, outer)?;
    Ok(())
}

fn default_window() -> Window {
    Window {
        title: "WRECKSHOP".into(),
        ..default()
    }
}

fn configure_presentation(app: &mut App, frame_control: bool, window: Window) {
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

#[cfg(all(test, windows, debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]
mod initial_descriptor_tests {
    use super::*;
    include!("cases/steady_initial_descriptor_preserves_ordinary_defaults.rs");
    include!("cases/paired_initial_layout_preserves_window_controls.rs");
}
