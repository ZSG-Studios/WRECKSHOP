//! Functional frame evidence. Enable separately from timed captures.

use std::any::TypeId;

use crate::shared::networking::LastConfirmed;
use bevy::{
    diagnostic::FrameCount,
    prelude::*,
    render::{
        Extract, ExtractSchedule, Render, RenderApp, RenderSystems,
        camera::ExtractedCamera,
        sync_world::{MainEntity, RenderEntity},
        view::{ExtractedView, visibility::RenderExtractedVisibleEntities},
    },
};

use super::{
    super::play::{Screen, ViewState},
    hud::Readout,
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
    floor: Option<Entity>,
    body: Option<(Entity, Vec3)>,
    sensor: Option<Entity>,
    mode_label: bool,
    controls_label: bool,
    tick_label: bool,
    owner_label: bool,
    cue_label: bool,
}

fn extract(
    mut commands: Commands,
    frame: Extract<Res<FrameCount>>,
    capture: Extract<Option<Res<super::super::play::capture::Capture>>>,
    view: Extract<Res<ViewState>>,
    last: Extract<Option<Res<LastConfirmed>>>,
    camera: Extract<Query<RenderEntity, With<LaneCamera>>>,
    floor: Extract<Query<Entity, With<LaneFloor>>>,
    body: Extract<Query<(Entity, &GlobalTransform), With<SharedBody>>>,
    sensor: Extract<Query<Entity, With<SensorCue>>>,
    labels: Extract<Query<(&Readout, &Text, &ComputedNode, &InheritedVisibility)>>,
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
    let mut sample = PresentationSample {
        h11_extract_qpc: pf1.and_then(|_| capture.as_ref()?.h11_extract()),
        frame: frame.0,
        pf1,
        screen: view.screen,
        epoch,
        tick: confirmed.map(|state| state.tick),
        owner: confirmed.and_then(|state| state.owner),
        cue_id: view.cue_id,
        camera: camera.single().ok(),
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
                        == format!(
                            "Confirmed tick {} | X {} mm",
                            state.tick, state.position_mm[0]
                        )
                });
            }
            Readout::Ownership => {
                sample.owner_label = confirmed.is_some_and(|state| match state.owner {
                    Some(id) => text.0 == format!("Controller | Player {id}"),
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
        &ExtractedCamera,
        &ExtractedView,
        &RenderExtractedVisibleEntities,
    )>,
) {
    let Some(sample) = sample else { return };
    let camera = sample.camera.and_then(|entity| cameras.get(entity).ok());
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
