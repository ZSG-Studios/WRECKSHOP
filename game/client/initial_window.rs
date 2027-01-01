//! Private initial descriptor companion for the separately selected Steady pair.
use bevy::{
    camera::{NormalizedRenderTarget, RenderTarget},
    diagnostic::FrameCount,
    ecs::system::NonSendMarker,
    prelude::*,
    render::{
        Extract, ExtractSchedule, Render, RenderApp, RenderSystems, camera::ExtractedCamera,
        sync_world::RenderEntity, view::ExtractedWindow,
    },
    window::{PrimaryWindow, RawHandleWrapper, WindowRef},
    winit::WINIT_WINDOWS,
};

pub(crate) use super::rendering::{MeasuredPrimaryWorkArea, SteadyRole};
use super::{play::{Screen, ViewState}, rendering::LaneCamera};
use crate::shared::networking::LastConfirmed;

/// Constructed only by the approved selected original-role startup owner.
/// No environment or ordinary Client path constructs this value.
#[derive(Clone, Copy, Resource)]
pub(crate) struct InitialWindow {
    pub run: u64,
    pub session: u64,
    pub capture: u64,
    pub role: SteadyRole,
    pub attempt: u32,
    pub pid: u32,
    pub work: MeasuredPrimaryWorkArea,
}

impl InitialWindow {
    pub(super) fn verify(&self) -> Result<(), String> {
        let matches = |name, expected| {
            std::env::var(name).ok().and_then(|value| value.parse::<u64>().ok()) == Some(expected)
        };
        if self.attempt != 1 || self.pid != std::process::id()
            || self.run == 0 || self.session == 0 || self.capture == 0
            || !matches("WRECKSHOP_CAPTURE_RUN_ID", self.run)
            || !matches("WRECKSHOP_CAPTURE_SESSION_ID", self.session)
            || !matches("WRECKSHOP_CAPTURE_PROCESS_ID", self.capture)
        {
            return Err("Selected Steady initial window identity differs".into());
        }
        Ok(())
    }

    pub(super) fn install_observation(
        self, app: &mut App, expected: IVec2, outer: [u32; 2],
    ) -> Result<(), &'static str> {
        let render = app.get_sub_app_mut(RenderApp).ok_or("Selected Steady render app unavailable")?;
        render.init_resource::<RenderGeometry>()
            .add_systems(ExtractSchedule, extract_geometry)
            .add_systems(Render, describe_render_target
                .after(RenderSystems::PrepareViews)
                .before(RenderSystems::Render));
        app.insert_resource(self)
            .insert_resource(ExpectedWindow { expected, outer, observed: None })
            .add_systems(Last, describe_primary);
        Ok(())
    }
}

#[derive(Resource)]
struct ExpectedWindow {
    expected: IVec2,
    outer: [u32; 2],
    observed: Option<Entity>,
}

/// Geometry observation only. The supervisor separately verifies both baselines.
fn describe_primary(
    selection: Res<InitialWindow>,
    mut expected: ResMut<ExpectedWindow>,
    primary: Query<(Entity, Has<RawHandleWrapper>), With<PrimaryWindow>>,
    mut recorded: Local<bool>,
    mut exit: MessageWriter<AppExit>,
    _main_thread: NonSendMarker,
) {
    if *recorded { return; }
    let Ok((entity, true)) = primary.single() else { return };
    let observed = WINIT_WINDOWS.with_borrow(|windows| {
        let window = windows.get_window(entity)?;
        Some((window.outer_position().ok(), window.inner_size(), window.outer_size(), window.scale_factor()))
    });
    let Some((position, inner, outer, scale)) = observed else { return };
    *recorded = true;
    let at = position.map(|at| [at.x, at.y]);
    let qualified = at == Some(expected.expected.to_array())
        && [inner.width, inner.height] == [1280, 720]
        && [outer.width, outer.height] == expected.outer
        && scale == 1.0;
    let role = match selection.role { SteadyRole::A => "A", SteadyRole::B => "B" };
    println!(
        "client_steady_initial_geometry run={} session={} capture={} role={} attempt={} pid={} primary_entity={} outer_position={at:?} client_px={:?} outer_px={:?} geometry_matches={qualified}",
        selection.run, selection.session, selection.capture, role,
        selection.attempt, selection.pid, entity.to_bits(),
        [inner.width, inner.height], [outer.width, outer.height],
    );
    if qualified {
        expected.observed = Some(entity);
    } else {
        exit.write(AppExit::error());
    }
}

#[derive(Default, Resource)]
struct RenderGeometry {
    candidate: Option<GeometryCandidate>,
    emitted: bool,
}

struct GeometryCandidate {
    selection: InitialWindow,
    frame: u32,
    epoch: u64,
    tick: u64,
    primary: Entity,
    window: Entity,
    camera: Entity,
    viewport: UVec2,
    viewport_origin: UVec2,
    target_extent: UVec2,
}

fn extract_geometry(
    mut state: ResMut<RenderGeometry>,
    selection: Extract<Res<InitialWindow>>,
    expected: Extract<Res<ExpectedWindow>>,
    frame: Extract<Res<FrameCount>>,
    view: Extract<Res<ViewState>>,
    confirmed: Extract<Option<Res<LastConfirmed>>>,
    primary: Extract<Query<(Entity, &RenderEntity, Has<RawHandleWrapper>), With<PrimaryWindow>>>,
    lane: Extract<Query<(&Camera, &RenderTarget, &RenderEntity), With<LaneCamera>>>,
) {
    if state.emitted { return; }
    state.candidate = (|| {
        let observation = confirmed.as_ref()?.0.as_ref()?;
        if view.screen != Screen::Movement || view.confirmed.as_ref() != Some(&observation.state) {
            return None;
        }
        let (entity, window, true) = primary.single().ok()? else { return None };
        let (camera, target, mapped_camera) = lane.single().ok()?;
        let primary_target = RenderTarget::Window(WindowRef::Primary).normalize(Some(entity));
        if expected.observed != Some(entity) || !camera.is_active
            || target.normalize(Some(entity)) != primary_target
        {
            return None;
        }
        Some(GeometryCandidate {
            selection: **selection,
            frame: frame.0,
            epoch: observation.epoch,
            tick: observation.state.tick,
            primary: entity,
            window: window.id(),
            camera: mapped_camera.id(),
            viewport: camera.physical_viewport_size()?,
            viewport_origin: camera.viewport.as_ref().map_or(UVec2::ZERO, |viewport| viewport.physical_position),
            target_extent: camera.physical_target_size()?,
        })
    })();
}

// An acquired, current render target is render geometry only. Native display
// timings and continuity are independently qualified by the supervised run.
fn describe_render_target(
    mut state: ResMut<RenderGeometry>,
    windows: Query<&ExtractedWindow, With<PrimaryWindow>>,
    cameras: Query<&ExtractedCamera>,
) {
    let Some(sample) = state.candidate.take() else { return };
    let Ok(window) = windows.get(sample.window) else { return };
    let Ok(camera) = cameras.get(sample.camera) else { return };
    let target = WindowRef::Primary.normalize(Some(sample.primary)).map(NormalizedRenderTarget::Window);
    if window.swap_chain_texture.is_none() || camera.target != target
        || camera.physical_viewport_size != Some(sample.viewport)
        || camera.viewport.as_ref().map_or(UVec2::ZERO, |viewport| viewport.physical_position)
            != sample.viewport_origin
        || camera.physical_target_size != Some(sample.target_extent)
    {
        return;
    }
    let extent = [window.physical_width, window.physical_height];
    let viewport = sample.viewport.to_array();
    let target = sample.target_extent.to_array();
    let qualified = extent == [1280, 720] && target == extent && viewport == extent
        && sample.viewport_origin == UVec2::ZERO;
    let id = sample.selection;
    let role = match id.role { SteadyRole::A => "A", SteadyRole::B => "B" };
    println!(
        "client_steady_render_geometry run={} session={} capture={} role={} attempt={} pid={} primary_entity={} bevy_frame={} epoch={} confirmed_tick={} surface_px={extent:?} target_px={target:?} viewport_px={viewport:?} geometry_matches={qualified}",
        id.run, id.session, id.capture, role, id.attempt, id.pid, sample.primary.to_bits(),
        sample.frame, sample.epoch, sample.tick,
    );
    state.emitted = true;
}
