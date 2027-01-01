//! Functional frame evidence. Enable separately from timed captures.

use std::any::TypeId;

use crate::shared::networking::LastConfirmed;
use bevy::{
    camera::RenderTarget,
    diagnostic::FrameCount,
    prelude::*,
    render::{
        Extract, ExtractSchedule, Render, RenderApp, RenderSystems,
        camera::ExtractedCamera,
        sync_world::{MainEntity, RenderEntity},
        view::{ExtractedView, visibility::RenderExtractedVisibleEntities},
    },
    window::{DisplayTarget, PrimaryWindow, RawHandleWrapper, WindowRef},
};

use super::{
    super::play::{Screen, ViewState},
    hud::{Readout, format_readout},
    lane::{LaneCamera, LaneFloor, SensorCue, SharedBody},
};

pub(super) fn install(app: &mut App) {
    if std::env::var("WRECKSHOP_PRESENTATION_TRACE")
        .ok()
        .as_deref()
        != Some("1")
    {
        return;
    }
    if let Some(render) = app.get_sub_app_mut(RenderApp) {
        render.add_systems(ExtractSchedule, extract).add_systems(
            Render,
            observe
                .after(RenderSystems::ExtractCommands)
                .before(RenderSystems::PrepareAssets),
        );
    }
}

#[derive(Resource)]
struct PresentationSample {
    h11_extract_qpc: Option<i64>,
    frame: u32,
    pf1: Option<(u64, &'static str)>,
    screen: Screen,
    epoch: Option<u64>,
    tick: Option<u64>,
    owner: Option<u64>,
    cue_id: Option<u64>,
    camera: Option<Entity>,
    viewport_source: ViewportSource,
    floor: Option<Entity>,
    body: Option<(Entity, Vec3)>,
    sensor: Option<Entity>,
    mode_label: bool,
    controls_label: bool,
    tick_label: bool,
    owner_label: bool,
    cue_label: bool,
}

struct ViewportSource {
    camera_count: usize,
    main_camera: Option<Entity>,
    window_count: usize,
    primary_window: Option<Entity>,
    active: Option<bool>,
    target_is_primary: Option<bool>,
    native_extent: Option<[u32; 2]>,
    computed_viewport: Option<[u32; 2]>,
    computed_target: Option<[u32; 2]>,
    native_handle: Option<bool>,
    display_target: Option<bool>,
}

#[derive(Default)]
struct ViewportTransitions {
    drawable_seen: bool,
    loss_seen: bool,
    recovery_seen: bool,
}

fn extract(
    mut commands: Commands,
    frame: Extract<Res<FrameCount>>,
    capture: Extract<Option<Res<super::super::play::capture::Capture>>>,
    view: Extract<Res<ViewState>>,
    last: Extract<Option<Res<LastConfirmed>>>,
    camera: Extract<
        Query<(Entity, Option<&RenderEntity>, Option<&Camera>, Option<&RenderTarget>), With<LaneCamera>>,
    >,
    primary: Extract<
        Query<(Entity, &Window, Has<RawHandleWrapper>, Has<DisplayTarget>), With<PrimaryWindow>>,
    >,
    floor: Extract<Query<Entity, With<LaneFloor>>>,
    body: Extract<Query<(Entity, &GlobalTransform), With<SharedBody>>>,
    sensor: Extract<Query<Entity, With<SensorCue>>>,
    labels: Extract<Query<(&Readout, &Text, &ComputedNode, &InheritedVisibility)>>,
    mut formatted: Local<String>,
) {
    let confirmed = view
        .confirmed
        .as_ref()
        .filter(|_| view.screen == Screen::Movement);
    let epoch = last
        .as_ref()
        .and_then(|last| last.0.as_ref())
        .filter(|observation| confirmed == Some(&observation.state))
        .map(|observation| observation.epoch);
    let pf1 = epoch
        .zip(confirmed.map(|state| state.tick))
        .and_then(|(epoch, tick)| capture.as_ref()?.render_frame_key(epoch, tick));
    let camera_row = camera.single().ok();
    let primary_row = primary.single().ok();
    let app_camera = camera_row.and_then(|(_, _, camera, _)| camera);
    let target_is_primary = camera_row.and_then(|(_, _, _, target)| {
        let (window, ..) = primary_row?;
        Some(match target? {
            RenderTarget::Window(WindowRef::Primary) => true,
            RenderTarget::Window(WindowRef::Entity(entity)) => *entity == window,
            _ => false,
        })
    });
    let mut sample = PresentationSample {
        h11_extract_qpc: pf1.and_then(|_| capture.as_ref()?.h11_extract()),
        frame: frame.0,
        pf1,
        screen: view.screen,
        epoch,
        tick: confirmed.map(|state| state.tick),
        owner: confirmed.and_then(|state| state.owner),
        cue_id: view.cue_id,
        camera: camera_row.and_then(|(_, mapped, _, _)| mapped.map(|entity| entity.id())),
        viewport_source: ViewportSource {
            camera_count: camera_row.map_or_else(|| camera.iter().take(2).count(), |_| 1),
            main_camera: camera_row.map(|(entity, ..)| entity),
            window_count: primary_row.map_or_else(|| primary.iter().take(2).count(), |_| 1),
            primary_window: primary_row.map(|(entity, ..)| entity),
            active: app_camera.map(|camera| camera.is_active),
            target_is_primary,
            native_extent: primary_row.map(|(_, window, ..)| {
                [window.physical_width(), window.physical_height()]
            }),
            computed_viewport: app_camera.and_then(Camera::physical_viewport_size).map(|size| size.to_array()),
            computed_target: app_camera.and_then(Camera::physical_target_size).map(|size| size.to_array()),
            native_handle: primary_row.map(|(_, _, handle, _)| handle),
            display_target: primary_row.map(|(_, _, _, display)| display),
        },
        floor: floor.single().ok(),
        body: body
            .single()
            .ok()
            .map(|(id, pose)| (id, pose.translation())),
        sensor: sensor.single().ok(),
        mode_label: false,
        controls_label: false,
        tick_label: false,
        owner_label: false,
        cue_label: false,
    };
    for (label, text, layout, inherited) in labels.iter() {
        let size = layout.size();
        if !inherited.get() || size.x <= 0.0 || size.y <= 0.0 {
            continue;
        }
        match label {
            Readout::Mode => {
                sample.mode_label = text.0
                    == match view.screen {
                        Screen::Blank => "Blank experience",
                        Screen::Waiting => "Movement session",
                        Screen::Movement => "Movement lane",
                    };
            }
            Readout::Confirmation => {
                sample.tick_label = confirmed.is_some_and(|state| {
                    text.0
                        == format_readout(
                            &mut formatted,
                            format_args!(
                                "Confirmed tick {} | X {} mm",
                                state.tick, state.position_mm[0]
                            ),
                        )
                });
            }
            Readout::Ownership => {
                sample.owner_label = confirmed.is_some_and(|state| match state.owner {
                    Some(id) => {
                        text.0
                            == format_readout(&mut formatted, format_args!("Controller | Player {id}"))
                    }
                    None => text.0 == "Controller | Unclaimed",
                });
            }
            Readout::Cue => {
                sample.cue_label = text.0 == "Sensor entry confirmed";
            }
            Readout::Controls => {
                sample.controls_label = text.0.contains(match view.screen {
                    Screen::Blank => "Enter",
                    Screen::Waiting => "orbit",
                    Screen::Movement => "Space take control",
                });
            }
            _ => {}
        }
    }
    commands.insert_resource(sample);
}

pub(super) fn contains_mesh(visible: &RenderExtractedVisibleEntities, mesh: MainEntity) -> bool {
    // Bevy can leave the render entity as PLACEHOLDER for 3D meshes.
    visible
        .classes
        .get(&TypeId::of::<Mesh3d>())
        .is_some_and(|class| class.entities.iter().any(|(_, main)| *main == mesh))
}

fn observe(
    sample: Option<Res<PresentationSample>>,
    cameras: Query<(
        Option<&ExtractedCamera>,
        Option<&ExtractedView>,
        Option<&RenderExtractedVisibleEntities>,
    )>,
    mut viewport: Local<ViewportTransitions>,
) {
    let Some(sample) = sample else { return };
    let camera_components = sample.camera.and_then(|entity| cameras.get(entity).ok());
    let source = &sample.viewport_source;
    let camera = camera_components.and_then(|(camera, view, visible)| {
        let camera = camera?;
        // Bevy can leave an older extracted tuple when current target metadata is unavailable.
        let viewport = source.computed_viewport?;
        let target = source.computed_target?;
        if viewport.contains(&0)
            || target.contains(&0)
            || camera.physical_viewport_size.map(|size| size.to_array()) != Some(viewport)
            || camera.physical_target_size.map(|size| size.to_array()) != Some(target)
        {
            return None;
        }
        Some((camera, view?, visible?))
    });
    if sample.screen == Screen::Movement {
        let drawable = camera.is_some()
            && source.native_extent.is_some_and(|size| !size.contains(&0))
            && source.active == Some(true)
            && source.target_is_primary == Some(true)
            && source.native_handle == Some(true)
            && source.display_target == Some(true);
        let phase = if drawable {
            viewport.drawable_seen = true;
            if viewport.loss_seen && !viewport.recovery_seen {
                viewport.recovery_seen = true;
                Some("recovered")
            } else {
                None
            }
        } else if viewport.drawable_seen && !viewport.loss_seen {
            viewport.loss_seen = true;
            Some("lost")
        } else {
            None
        };
        if let Some(phase) = phase {
            let render_components = camera_components.map(|(camera, view, visible)| {
                [camera.is_some(), view.is_some(), visible.is_some()]
            });
            let extracted_viewport = camera_components
                .and_then(|(camera, _, _)| camera?.physical_viewport_size)
                .map(|size| size.to_array());
            let extracted_target = camera_components
                .and_then(|(camera, _, _)| camera?.physical_target_size)
                .map(|size| size.to_array());
            println!(
                "client_viewport_transition phase={phase} bevy_frame={} pf1={:?} epoch={:?} confirmed_tick={:?} camera_count_capped={} primary_count_capped={} main_camera={:?} primary_window={:?} active={:?} target_is_primary={:?} native_extent={:?} computed_viewport={:?} computed_target={:?} native_handle={:?} display_target={:?} render_mapping={} render_components={render_components:?} extracted_viewport={extracted_viewport:?} extracted_target={extracted_target:?}",
                sample.frame, sample.pf1, sample.epoch, sample.tick,
                source.camera_count, source.window_count, source.main_camera, source.primary_window,
                source.active, source.target_is_primary,
                source.native_extent, source.computed_viewport, source.computed_target,
                source.native_handle, source.display_target, sample.camera.is_some(),
            );
        }
    }
    let visible = |id: Entity| {
        camera.is_some_and(|(_, _, visible)| contains_mesh(visible, MainEntity::from(id)))
    };
    let body_m = sample
        .body
        .filter(|(id, _)| visible(*id))
        .map(|(_, pose)| pose.to_array());
    let camera_m = camera.map(|(_, view, _)| view.world_from_view.translation().to_array());
    let camera_orientation =
        camera.map(|(_, view, _)| view.world_from_view.compute_transform().rotation.to_array());
    let extent =
        camera.and_then(|(camera, _, _)| camera.physical_viewport_size.map(|size| size.to_array()));
    let h11_suffix = sample
        .h11_extract_qpc
        .map(|at| format!(" h11_extract_qpc={at}"))
        .unwrap_or_default();
    let (pf1_frame, pf1_status) = sample.pf1.map_or((None, "unavailable"), |(frame, status)| {
        (Some(frame), status)
    });
    println!(
        "client_render_extraction bevy_frame={} screen={:?} epoch={:?} confirmed_tick={:?} owner={:?} cue_id={:?} viewport={extent:?} camera_m={camera_m:?} camera_xyzw={camera_orientation:?} visible_body_m={body_m:?} visible_sensor_cue={} ui_mode={} ui_controls={} ui_tick={} ui_owner={} ui_cue={} visible_floor={} pf1_frame={pf1_frame:?} pf1_status={pf1_status}{h11_suffix}",
        sample.frame,
        sample.screen,
        sample.epoch,
        sample.tick,
        sample.owner,
        sample.cue_id,
        sample.sensor.is_some_and(&visible),
        sample.mode_label,
        sample.controls_label,
        sample.tick_label,
        sample.owner_label,
        sample.cue_label,
        sample.floor.is_some_and(&visible),
    );
}
