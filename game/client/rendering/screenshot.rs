//! Bounded, opt-in functional evidence from Bevy's primary-window readback.

use std::{
    ffi::OsStr,
    fs,
    path::{Path, PathBuf},
    sync::{
        Arc,
        atomic::{AtomicU64, Ordering},
    },
    time::Duration,
};

use crate::shared::networking::LastConfirmed;
use bevy::{
    diagnostic::{FrameCount, update_frame_count},
    pbr::SpecializedMaterialPipelineCache,
    prelude::*,
    render::{
        Extract, ExtractSchedule, Render, RenderApp, RenderSystems,
        render_resource::PipelineCache,
        sync_world::{MainEntity, RenderEntity},
        view::screenshot::{Capturing, Screenshot, ScreenshotCaptured},
        view::{ExtractedView, visibility::RenderExtractedVisibleEntities},
    },
    window::PrimaryWindow,
};

use super::{
    super::play::{FrameControlSample, FrameControlSampleSet, Screen, ViewState},
    frame_control::{self, Control, ControlImage, Sample},
    frame_probe,
    frame_writer::{FrameCaptureDrain, OrdinaryReadback, Request},
    hud::{ContactFlash, Readout},
    lane::{LaneCamera, LaneFloor, SensorCue, SharedBody},
    observation::contains_mesh,
};

const WARM_FRAMES: u32 = 12;
const WARM_TIME: Duration = Duration::from_millis(500);
const READBACK_LIMIT: Duration = Duration::from_secs(5);
const MAX_ATTEMPTS: u8 = 3;
const FLOOR: u64 = 1;
const BODY: u64 = 2;
const CUE: u64 = 4;
const VISIBLE_SHIFT: u32 = 3;
const FRAME_SHIFT: u32 = 6;

#[derive(Clone, Default, Resource)]
struct SceneReady(Arc<AtomicU64>);

#[derive(Resource)]
struct SceneInputs {
    frame: u32,
    camera: Option<Entity>,
    meshes: [Option<Entity>; 3],
}

fn extract_scene(
    mut commands: Commands,
    frame: Extract<Res<FrameCount>>,
    camera: Extract<Query<RenderEntity, With<LaneCamera>>>,
    floor: Extract<Query<Entity, With<LaneFloor>>>,
    body: Extract<Query<Entity, With<SharedBody>>>,
    cue: Extract<Query<Entity, With<SensorCue>>>,
) {
    commands.insert_resource(SceneInputs {
        frame: frame.0,
        camera: camera.single().ok(),
        meshes: [floor.single().ok(), body.single().ok(), cue.single().ok()],
    });
}

fn publish_scene_ready(
    inputs: Option<Res<SceneInputs>>,
    ready: Res<SceneReady>,
    views: Query<(&ExtractedView, &RenderExtractedVisibleEntities)>,
    specialized: Option<Res<SpecializedMaterialPipelineCache>>,
    pipelines: Option<Res<PipelineCache>>,
) {
    let Some(inputs) = inputs else {
        ready.0.store(0, Ordering::Release);
        return;
    };
    let mut bits = 0;
    let mut visible_bits = 0;
    if let Some((view, visible)) = inputs.camera.and_then(|camera| views.get(camera).ok()) {
        let view_pipelines = specialized
            .as_ref()
            .and_then(|cache| cache.get(&view.retained_view_entity));
        for (index, mesh) in inputs.meshes.iter().enumerate() {
            let Some(mesh) = *mesh else { continue };
            let mesh = MainEntity::from(mesh);
            if !contains_mesh(visible, mesh) {
                continue;
            }
            visible_bits |= 1 << index;
            if let (Some(id), Some(pipelines)) = (
                view_pipelines.and_then(|cache| cache.get(&mesh)),
                &pipelines,
            ) && pipelines.get_render_pipeline(*id).is_some()
            {
                bits |= 1 << index;
            }
        }
    }
    ready.0.store(
        ((u64::from(inputs.frame) + 1) << FRAME_SHIFT) | (visible_bits << VISIBLE_SHIFT) | bits,
        Ordering::Release,
    );
}

/// Match the portable Launch output to the original trace and client role.
/// The stage and receipt must belong to the same canonical repository .data.
fn launcher_frame_destination(
    cwd: &Path,
    session_root: &Path,
    trace_name: &OsStr,
    run: u64,
    session: u64,
    process: u64,
) -> Option<PathBuf> {
    if run == 0 || run != session {
        return None;
    }
    let role = match process.checked_sub(session)? {
        2 => "A",
        3 => "B",
        4 => "BClean",
        5 => "BCrash",
        6 => "Blank",
        _ => return None,
    };
    if trace_name != OsStr::new(&format!("{role}.trace.jsonl")) {
        return None;
    }

    let stage = cwd.parent()?;
    let runs = stage.parent()?.parent()?;
    let data = runs.ancestors().nth(4)?;
    let realm = if role == "Blank" { "blank" } else { "movement" };
    if cwd.file_name()? != realm || stage.file_name()? != "stage"
        || data.file_name()? != ".data"
        || runs.strip_prefix(data).ok()? != Path::new("testing/experiences/movement/multiplayer")
    {
        return None;
    }

    let id = session_root.file_name()?.to_str()?;
    if id.len() != 36 || !id.bytes().enumerate().all(|(index, byte)| {
        if matches!(index, 8 | 13 | 18 | 23) { byte == b'-' } else { byte.is_ascii_hexdigit() }
    }) || session_root != data.join("validation/launch").join(id)
    {
        return None;
    }
    Some(session_root.join("frames").join(role))
}

fn frame_output_directory(requested: &Path) -> Option<PathBuf> {
    let directory = fs::canonicalize(requested).ok()?;
    if !directory.is_dir() {
        return None;
    }
    if fs::canonicalize(".data")
        .is_ok_and(|data| directory != data && directory.starts_with(data))
    {
        return Some(directory);
    }
    if !std::env::var_os("WRECKSHOP_LIVE_TRACE").is_some_and(|value| !value.is_empty()) {
        return None;
    }
    let capture = std::env::var_os("WRECKSHOP_CLIENT_CAPTURE")?;
    let capture = Path::new(&capture);
    let session_root = fs::canonicalize(capture.parent()?).ok()?;
    let cwd = fs::canonicalize(std::env::current_dir().ok()?).ok()?;
    let read_id = |name| std::env::var(name).ok()?.parse::<u64>().ok();
    let expected = launcher_frame_destination(
        &cwd,
        &session_root,
        capture.file_name()?,
        read_id("WRECKSHOP_CAPTURE_RUN_ID")?,
        read_id("WRECKSHOP_CAPTURE_SESSION_ID")?,
        read_id("WRECKSHOP_CAPTURE_PROCESS_ID")?,
    )?;
    // Preserve the physical containment and process ownership of the writer.
    // A linked frames tree or redirected role leaf cannot match this path.
    (directory == expected && fs::symlink_metadata(requested).ok()?.file_type().is_dir())
        .then_some(directory)
}

pub(super) fn install(app: &mut App) {
    let Some(dir) = std::env::var_os("WRECKSHOP_FRAME_DIR") else {
        return;
    };
    let Some(directory) = frame_output_directory(Path::new(&dir)) else {
        error!("WRECKSHOP_FRAME_DIR needs an existing local or original launcher frame directory");
        return;
    };
    if app.get_sub_app(RenderApp).is_none() {
        error!("WRECKSHOP_FRAME_DIR requested without a render app");
        return;
    }
    let writer = match FrameCaptureDrain::start(directory.clone()) {
        Ok(writer) => writer,
        Err(error) => {
            error!("WRECKSHOP_FRAME_DIR could not start the PNG writer: {error}");
            return;
        }
    };
    let render = app.get_sub_app_mut(RenderApp).expect("checked render app");
    let ready = SceneReady::default();
    render
        .insert_resource(ready.clone())
        .add_systems(ExtractSchedule, extract_scene)
        .add_systems(
            Render,
            publish_scene_ready
                .after(RenderSystems::Render)
                .before(RenderSystems::Cleanup),
        );
    let control = frame_control::install(render);
    let trace_cutoff = control.is_some();
    if let Some(control) = control {
        app.insert_resource(control);
        #[cfg(all(windows, debug_assertions))]
        if app.world().contains_resource::<super::late_frames::Armed>() {
            super::late_frames::install(app);
        }
        frame_probe::install(app, directory);
    }
    app.insert_resource(ready);
    app.insert_resource(writer);
    app.insert_resource(FrameOutput {
        attempts: [0; 3],
        finished: [false; 3],
        warm: None,
        wait: None,
        logged_ordinary_yield: false,
        logged_movement_view_loss: false,
        cutoff_trace: trace_cutoff.then(CutoffTrace::default),
    })
    .add_systems(First, confirm_extraction)
    .add_systems(
        Last,
        (
            request
                .after(update_frame_count)
                .after(FrameControlSampleSet),
            finish_update,
        )
            .chain(),
    );
}

#[derive(Resource)]
struct FrameOutput {
    attempts: [u8; 3],
    finished: [bool; 3],
    warm: Option<Warmup>,
    wait: Option<ReadinessWait>,
    logged_ordinary_yield: bool,
    logged_movement_view_loss: bool,
    cutoff_trace: Option<CutoffTrace>,
}

#[derive(Default)]
struct CutoffTrace {
    blocker: Option<(u32, &'static str)>,
    scene: Option<(u32, u64)>,
    last_warm: Option<(u32, Duration)>,
    movement_request: Option<u32>,
    movement_raw: Option<u32>,
}

impl CutoffTrace {
    fn report(self, frame: u32, extraction: usize, now: Duration, active_warm: bool) {
        let (blocker_frame, blocker) = self
            .blocker
            .map_or((None, "unavailable"), |(f, reason)| (Some(f), reason));
        let scene_read_frame = self.scene.map(|(f, _)| f);
        let scene_frame = self
            .scene
            .and_then(|(_, bits)| (bits >> FRAME_SHIFT).checked_sub(1));
        let compiled_mask = self
            .scene
            .map(|(_, bits)| bits & ((1 << VISIBLE_SHIFT) - 1));
        let warm_frame = self.last_warm.map(|(f, _)| f);
        let warm_elapsed_ns = self
            .last_warm
            .map(|(_, began)| now.saturating_sub(began).as_nanos());
        println!(
            "client_frame_control_cutoff_readiness bevy_frame={frame} extraction={extraction} blocker={blocker} blocker_frame={blocker_frame:?} scene_read_frame={scene_read_frame:?} scene_frame={scene_frame:?} compiled_mask={compiled_mask:?} warm_frame={warm_frame:?} warm_elapsed_ns={warm_elapsed_ns:?} warm_active={active_warm} movement_request_frame={:?} movement_raw_frame={:?}",
            self.movement_request, self.movement_raw,
        );
    }
}

struct ReadinessWait {
    screen: Screen,
    began: Duration,
    reported: bool,
}

impl FrameOutput {
    fn note_movement_view_loss(
        &mut self,
        frame: u32,
        reason: &'static str,
        window: Option<&Window>,
        camera: Option<&Camera>,
    ) {
        self.logged_movement_view_loss = true;
        let native_extent =
            window.map(|window| [window.physical_width(), window.physical_height()]);
        let focused = window.map(|window| window.focused);
        let camera_active = camera.map(|camera| camera.is_active);
        let viewport = camera
            .and_then(Camera::physical_viewport_size)
            .map(|size| size.to_array());
        let target_extent = camera
            .and_then(Camera::physical_target_size)
            .map(|size| size.to_array());
        println!(
            "client_frame_readback_view_loss bevy_frame={frame} reason={reason} native_extent={native_extent:?} focused={focused:?} camera_active={camera_active:?} viewport={viewport:?} target_extent={target_extent:?}"
        );
    }

    fn note_blocker(&mut self, frame: u32, reason: &'static str) {
        if let Some(trace) = &mut self.cutoff_trace {
            trace.blocker = Some((frame, reason));
        }
    }

    fn wait_for(&mut self, screen: Screen, reason: &'static str, now: Duration, frame: u32) {
        self.note_blocker(frame, reason);
        self.warm = None;
        let index = match screen {
            Screen::Blank => 0,
            Screen::Movement => 1,
            Screen::Waiting => {
                self.wait = None;
                return;
            }
        };
        if self.finished[index] || self.attempts[index] >= MAX_ATTEMPTS {
            return;
        }
        if !self.wait.as_ref().is_some_and(|wait| wait.screen == screen) {
            self.wait = Some(ReadinessWait {
                screen,
                began: now,
                reported: false,
            });
        }
        if let Some(wait) = &mut self.wait
            && !wait.reported
            && now.saturating_sub(wait.began) >= Duration::from_secs(3)
        {
            warn!(
                "client_frame_readback_wait screen={screen:?} bevy_frame={frame} reason={reason}"
            );
            wait.reported = true;
        }
    }
}

struct Warmup {
    key: (Screen, Entity, [u32; 2], UVec2),
    frame: u32,
    began: Duration,
}

#[derive(Component)]
pub(super) struct RequestedFrame {
    pub(super) readback: Request,
    pub(super) control: Option<ControlImage>,
    extracted: bool,
    delivered: bool,
    requested_at: Duration,
}

fn movement_writer_frame(armed: bool, ordinary: Option<OrdinaryReadback>) -> Option<u32> {
    ordinary
        .filter(|readback| armed && readback.raw_received)
        .map(|readback| readback.frame)
}

fn movement_write_allows_control(writer_frame: Option<u32>, contact_ready: bool) -> bool {
    writer_frame.is_some() && !contact_ready
}

fn capture_view(
    window: Option<(Entity, &Window)>,
    camera: Option<&Camera>,
) -> Result<(Entity, [u32; 2], UVec2), &'static str> {
    let (Some((window, size)), Some(camera)) = (window, camera) else {
        return Err("primary_window_or_lane_camera_missing");
    };
    let extent = [size.physical_width(), size.physical_height()];
    let Some(viewport) = camera
        .physical_viewport_size()
        .filter(|v| v.x > 0 && v.y > 0)
    else {
        return Err("camera_viewport_missing");
    };
    if !camera.is_active || extent.contains(&0) {
        return Err("camera_inactive_or_window_empty");
    }
    Ok((window, extent, viewport))
}

fn request(
    mut commands: Commands,
    frame: Res<FrameCount>,
    time: Res<Time<Real>>,
    view: Res<ViewState>,
    last_confirmed: Option<Res<LastConfirmed>>,
    flash: Res<ContactFlash>,
    scene: Res<SceneReady>,
    mut output: ResMut<FrameOutput>,
    window: Query<(Entity, &Window), With<PrimaryWindow>>,
    camera: Query<&Camera, With<LaneCamera>>,
    labels: Query<(&Readout, &ComputedNode, &InheritedVisibility)>,
    pending: Query<(&RequestedFrame, Has<Capturing>)>,
    sample: Option<Res<FrameControlSample>>,
    mut control: Option<ResMut<Control>>,
    drain: Res<FrameCaptureDrain>,
) {
    let mut writer = drain.ledger();
    writer.poll();
    output.finished = writer.finished;
    let current = sample.and_then(|sample| Sample::current(*sample, frame.0, view.cue_id));
    let previous = control.as_mut().and_then(|control| control.record(current));
    let movement_writer = movement_writer_frame(
        current.is_some() && control.is_some(),
        writer.ordinary_readback(1),
    );
    let pending_readback = pending.iter().any(|(request, capturing)| {
        !capturing
            || (request.control.is_none()
                && !(request.delivered && movement_writer == Some(request.readback.frame)))
    });
    let watch_view = view.screen == Screen::Movement
        && !output.logged_movement_view_loss
        && writer.ordinary_succeeded(1)
        && !writer.ordinary_succeeded(2);
    if pending_readback && !watch_view {
        output.note_blocker(frame.0, "pending_readback");
        return;
    }
    let native_window = window.single().ok();
    let lane_camera = camera.single().ok();
    let available_view = capture_view(native_window, lane_camera);
    if watch_view && let Err(reason) = available_view {
        output.note_movement_view_loss(
            frame.0,
            reason,
            native_window.map(|(_, window)| window),
            lane_camera,
        );
    }
    if pending_readback {
        output.note_blocker(frame.0, "pending_readback");
        return;
    }
    let now = time.elapsed();
    let (window, extent, viewport) = match available_view {
        Ok(view) => view,
        Err(reason) => {
            output.wait_for(view.screen, reason, now, frame.0);
            return;
        }
    };
    let laid_out = |matches: fn(&Readout) -> bool| {
        labels.iter().any(|(label, layout, visible)| {
            matches(label) && visible.get() && layout.size().x > 0.0 && layout.size().y > 0.0
        })
    };
    let confirmed = view.confirmed.as_ref();
    let ready_bits = scene.0.load(Ordering::Acquire);
    if let Some(trace) = &mut output.cutoff_trace {
        trace.scene = Some((frame.0, ready_bits));
    }
    let recent = (ready_bits >> FRAME_SHIFT)
        .checked_sub(1)
        .is_some_and(|rendered| frame.0.wrapping_sub(rendered as u32) <= 2);
    let movement_ready = confirmed.is_some()
        && laid_out(|label| matches!(label, Readout::Confirmation))
        && laid_out(|label| matches!(label, Readout::Ownership));
    let reason = match view.screen {
        Screen::Waiting => Some("awaiting_session"),
        _ if !recent => Some("render_sample_missing_or_stale"),
        _ if ready_bits & (FLOOR << VISIBLE_SHIFT) == 0 => {
            Some("floor_missing_from_camera_visibility")
        }
        _ if ready_bits & FLOOR == 0 => Some("floor_view_pipeline_pending"),
        _ if !laid_out(|label| matches!(label, Readout::Mode)) => Some("mode_label_layout_pending"),
        Screen::Blank if !laid_out(|label| matches!(label, Readout::Controls)) => {
            Some("controls_layout_pending")
        }
        Screen::Movement if !movement_ready => Some("confirmed_tick_or_owner_layout_pending"),
        Screen::Movement if ready_bits & (BODY << VISIBLE_SHIFT) == 0 => {
            Some("body_missing_from_camera_visibility")
        }
        Screen::Movement if ready_bits & BODY == 0 => Some("body_view_pipeline_pending"),
        _ => None,
    };
    if let Some(reason) = reason {
        output.wait_for(view.screen, reason, now, frame.0);
        return;
    }
    output.wait = None;
    let key = (view.screen, window, extent, viewport);
    if !output.warm.as_ref().is_some_and(|state| state.key == key) {
        output.note_blocker(frame.0, "warmup_start");
        if let Some(trace) = &mut output.cutoff_trace {
            trace.last_warm = Some((frame.0, now));
        }
        output.warm = Some(Warmup {
            key,
            frame: frame.0,
            began: now,
        });
        return;
    }
    let warm = output.warm.as_ref().expect("matching warmup");
    if frame.0.wrapping_sub(warm.frame) < WARM_FRAMES || now.saturating_sub(warm.began) < WARM_TIME
    {
        output.note_blocker(frame.0, "warmup_pending");
        return;
    }
    let available = |index: usize| !output.finished[index] && output.attempts[index] < MAX_ATTEMPTS;
    let contact_ready = view.screen == Screen::Movement
        && available(2)
        && ready_bits & CUE != 0
        && view.cue_id.is_some()
        && flash.active()
        && laid_out(|label| matches!(label, Readout::Cue));
    let regular = match view.screen {
        Screen::Blank if available(0) => Some(("blank", 0)),
        Screen::Movement if available(1) => Some(("movement", 1)),
        Screen::Movement if contact_ready => Some(("contact", 2)),
        _ => None,
    };
    let regular = match regular {
        Some((_, index)) if writer.ordinary_readback(index).is_some() => {
            if index != 1 || !movement_write_allows_control(movement_writer, contact_ready) {
                output.note_blocker(frame.0, "ordinary_readback_priority");
                return;
            }
            // The ordinary request already has raw pixels. Keep its writer and priority
            // over new ordinary work while allowing a control to use this extraction.
            None
        }
        regular => regular,
    };
    let (kind, index, image, attempt) = if let Some((kind, index)) = regular {
        // Sample the app's intended pose before extraction of this exact image.
        // Interpolation can advance again without another confirmed tick.
        if view.screen == Screen::Movement
            && let Some(observation) = last_confirmed.as_ref().and_then(|last| last.0.as_ref())
            && confirmed == Some(&observation.state)
        {
            println!(
                "client_frame_pose bevy_frame={} epoch={} tick={} body_id={} position_m={:?}",
                frame.0,
                observation.epoch,
                observation.state.tick,
                observation.state.body_id,
                view.position_m.to_array(),
            );
        }
        output.note_blocker(frame.0, "ordinary_request_priority");
        if index == 1
            && let Some(trace) = &mut output.cutoff_trace
        {
            trace.movement_request.get_or_insert(frame.0);
        }
        output.attempts[index] += 1;
        (kind, Some(index), None, output.attempts[index])
    } else if let Some(image) = control.and_then(|mut control| control.select(previous, current)) {
        (image.kind(), None, Some(image), 1)
    } else {
        output.note_blocker(frame.0, "control_not_selected");
        return;
    };
    if image.is_some()
        && let Some(ordinary_frame) = movement_writer
        && !output.logged_ordinary_yield
    {
        output.logged_ordinary_yield = true;
        println!(
            "client_frame_control_raw_ready ordinary_bevy_frame={ordinary_frame} bevy_frame={} kind={kind}",
            frame.0,
        );
    }
    println!(
        "client_frame_readback_request kind={kind} attempt={attempt} screen={:?} bevy_frame={}",
        view.screen, frame.0
    );
    let readback = Request {
        frame: frame.0,
        kind,
        mode: view.screen,
        tick: confirmed.map(|state| state.tick),
        cue: view.cue_id,
        extent,
        ordinary: index,
        attempt,
        max_attempts: if index.is_some() { MAX_ATTEMPTS } else { 1 },
    };
    writer.register(readback);
    commands
        .spawn((
            Screenshot::window(window),
            RequestedFrame {
                readback,
                control: image,
                extracted: false,
                delivered: false,
                requested_at: now,
            },
        ))
        .observe(save);
}

fn confirm_extraction(
    mut commands: Commands,
    frame: Res<FrameCount>,
    time: Res<Time<Real>>,
    mut requests: Query<(Entity, &mut RequestedFrame, Has<Capturing>)>,
    drain: Res<FrameCaptureDrain>,
) {
    let mut writer = drain.ledger();
    for (id, mut request, capturing) in &mut requests {
        if request.delivered {
            continue;
        }
        let requested = request.readback.frame;
        if request.extracted {
            if time.elapsed().saturating_sub(request.requested_at) >= READBACK_LIMIT {
                writer.fail(requested, "readback_timeout");
                commands.entity(id).despawn();
            }
            continue;
        }
        // Extraction runs between this frame's Last and the next frame's First.
        // Never let a request fall through to the renderer with a stale frame label.
        if capturing && requested == frame.0 {
            request.extracted = true;
        } else {
            writer.fail(requested, "extraction_not_observed");
            commands.entity(id).despawn();
        }
    }
}

fn save(
    mut captured: On<ScreenshotCaptured>,
    app_frame: Res<FrameCount>,
    control: Option<Res<Control>>,
    mut requests: Query<&mut RequestedFrame>,
    mut output: ResMut<FrameOutput>,
    drain: Res<FrameCaptureDrain>,
) {
    let Ok(mut request) = requests.get_mut(captured.entity) else {
        return;
    };
    if request.delivered {
        return;
    }
    request.delivered = true;
    let mut writer = drain.ledger();
    let frame = request.readback.frame;
    if control.is_some() {
        // Bevy dispatches ScreenshotCaptured from Update, before FrameCount increments in Last.
        let callback_bevy_frame = app_frame.0.wrapping_add(1);
        println!(
            "client_frame_control_callback kind={} request_bevy_frame={frame} callback_bevy_frame={callback_bevy_frame} attempt={} extracted={} width={} height={}",
            request.readback.kind,
            request.readback.attempt,
            request.extracted,
            captured.image.width(),
            captured.image.height(),
        );
    }
    if !request.extracted {
        writer.fail(frame, "unverified_extraction");
        return;
    }
    writer.receive(frame, std::mem::take(&mut captured.image));
    if request.readback.ordinary == Some(1)
        && let Some(trace) = &mut output.cutoff_trace
        && trace.movement_request == Some(frame)
        && movement_writer_frame(true, writer.ordinary_readback(1)) == Some(frame)
    {
        trace.movement_raw = Some(frame);
    }
}

fn successor_preemption(blocker: Option<(u32, &'static str)>, frame: u32) -> Option<&'static str> {
    let (blocked_frame, reason) = blocker?;
    (blocked_frame == frame && reason != "control_not_selected").then_some(reason)
}

fn finish_update(
    frame: Res<FrameCount>,
    time: Res<Time<Real>>,
    mut output: ResMut<FrameOutput>,
    control: Option<ResMut<Control>>,
    drain: Res<FrameCaptureDrain>,
) {
    let blocker = output.cutoff_trace.as_ref().and_then(|trace| trace.blocker);
    if let Some(mut control) = control
        && control.end_update(frame.0, successor_preemption(blocker, frame.0))
    {
        drain.ledger().release_controls();
        if let Some(trace) = output.cutoff_trace.take()
            && let Some(extraction) = control.cutoff_extraction()
        {
            trace.report(frame.0, extraction, time.elapsed(), output.warm.is_some());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    include!("cases/screenshot/diagnostic_can_yield_after_ordinary_raw_receipt.rs");

    include!("cases/screenshot/diagnostic_cannot_yield_before_ordinary_raw_receipt.rs");

    include!("cases/screenshot/staged_movement_uses_original_process_frame_directory.rs");

    include!("cases/screenshot/rejects_unrelated_frame_directory_from_staged_cwd.rs");
}
