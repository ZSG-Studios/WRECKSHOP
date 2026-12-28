//! Bounded, opt-in functional evidence from Bevy's primary-window readback.

use std::{
    fs::{self, File},
    io::{BufWriter, Write},
    path::PathBuf,
    sync::{
        Arc,
        atomic::{AtomicU64, Ordering},
    },
    time::Duration,
};

use bevy::{
    diagnostic::{FrameCount, update_frame_count},
    image::ImageFormat,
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
    super::play::{Screen, ViewState},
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

pub(super) fn install(app: &mut App) {
    let Some(dir) = std::env::var_os("WRECKSHOP_FRAME_DIR") else {
        return;
    };
    let directory = fs::canonicalize(dir)
        .ok()
        .zip(fs::canonicalize(".data").ok())
        .filter(|(dir, data)| dir.is_dir() && dir != data && dir.starts_with(data))
        .map(|(dir, _)| dir);
    let Some(directory) = directory else {
        error!("WRECKSHOP_FRAME_DIR needs an existing process directory under .data");
        return;
    };
    let Some(render) = app.get_sub_app_mut(RenderApp) else {
        error!("WRECKSHOP_FRAME_DIR requested without a render app");
        return;
    };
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
    app.insert_resource(ready);
    app.insert_resource(FrameOutput {
        directory,
        attempts: [0; 3],
        finished: [false; 3],
        warm: None,
        wait: None,
    })
    .add_systems(First, confirm_extraction)
    .add_systems(Last, request.after(update_frame_count));
}

#[derive(Resource)]
struct FrameOutput {
    directory: PathBuf,
    attempts: [u8; 3],
    finished: [bool; 3],
    warm: Option<Warmup>,
    wait: Option<ReadinessWait>,
}

struct ReadinessWait {
    screen: Screen,
    began: Duration,
    reported: bool,
}

impl FrameOutput {
    fn wait_for(&mut self, screen: Screen, reason: &str, now: Duration, frame: u32) {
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
struct RequestedFrame {
    frame: u32,
    mode: Screen,
    tick: Option<u64>,
    cue: Option<u64>,
    kind: &'static str,
    index: usize,
    extracted: bool,
    extent: [u32; 2],
    requested_at: Duration,
}

fn request(
    mut commands: Commands,
    frame: Res<FrameCount>,
    time: Res<Time<Real>>,
    view: Res<ViewState>,
    flash: Res<ContactFlash>,
    scene: Res<SceneReady>,
    mut output: ResMut<FrameOutput>,
    window: Query<(Entity, &Window), With<PrimaryWindow>>,
    camera: Query<&Camera, With<LaneCamera>>,
    labels: Query<(&Readout, &ComputedNode, &InheritedVisibility)>,
    pending: Query<(), With<RequestedFrame>>,
) {
    if !pending.is_empty() {
        return;
    }
    let now = time.elapsed();
    let (Ok((window, size)), Ok(camera)) = (window.single(), camera.single()) else {
        output.wait_for(
            view.screen,
            "primary_window_or_lane_camera_missing",
            now,
            frame.0,
        );
        return;
    };
    let extent = [size.physical_width(), size.physical_height()];
    let Some(viewport) = camera
        .physical_viewport_size()
        .filter(|v| v.x > 0 && v.y > 0)
    else {
        output.wait_for(view.screen, "camera_viewport_missing", now, frame.0);
        return;
    };
    if !camera.is_active || extent.contains(&0) {
        output.wait_for(view.screen, "camera_inactive_or_window_empty", now, frame.0);
        return;
    }
    let laid_out = |matches: fn(&Readout) -> bool| {
        labels.iter().any(|(label, layout, visible)| {
            matches(label) && visible.get() && layout.size().x > 0.0 && layout.size().y > 0.0
        })
    };
    let confirmed = view.confirmed.as_ref();
    let ready_bits = scene.0.load(Ordering::Acquire);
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
        return;
    }
    let available = |index: usize| !output.finished[index] && output.attempts[index] < MAX_ATTEMPTS;
    let (kind, index) = match view.screen {
        Screen::Blank if available(0) => ("blank", 0),
        Screen::Movement if available(1) => ("movement", 1),
        Screen::Movement
            if available(2)
                && ready_bits & CUE != 0
                && view.cue_id.is_some()
                && flash.active()
                && laid_out(|label| matches!(label, Readout::Cue)) =>
        {
            ("contact", 2)
        }
        _ => return,
    };
    output.attempts[index] += 1;
    let attempt = output.attempts[index];
    println!(
        "client_frame_readback_request kind={kind} attempt={attempt} screen={:?} bevy_frame={}",
        view.screen, frame.0
    );
    commands
        .spawn((
            Screenshot::window(window),
            RequestedFrame {
                frame: frame.0,
                mode: view.screen,
                tick: confirmed.map(|state| state.tick),
                cue: view.cue_id,
                kind,
                index,
                extracted: false,
                extent,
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
) {
    for (id, mut request, capturing) in &mut requests {
        if request.extracted {
            if time.elapsed().saturating_sub(request.requested_at) >= READBACK_LIMIT {
                error!(
                    "client_frame_readback_error kind={} bevy_frame={} readback_timeout",
                    request.kind, request.frame
                );
                commands.entity(id).despawn();
            }
            continue;
        }
        // Extraction runs between this frame's Last and the next frame's First.
        // Never let a request fall through to the renderer with a stale frame label.
        if capturing && request.frame == frame.0 {
            request.extracted = true;
        } else {
            error!(
                "client_frame_readback_error kind={} bevy_frame={} extraction_not_observed",
                request.kind, request.frame
            );
            commands.entity(id).despawn();
        }
    }
}

fn save(
    captured: On<ScreenshotCaptured>,
    requests: Query<&RequestedFrame>,
    mut output: ResMut<FrameOutput>,
) {
    let Ok(request) = requests.get(captured.entity) else {
        return;
    };
    if !request.extracted {
        error!("client_frame_readback_error unverified_extraction");
        return;
    }
    let image = &captured.image;
    let path = output.directory.join(format!("{}.png", request.kind));
    let write_png = || -> Result<(), Box<dyn std::error::Error>> {
        if [image.width(), image.height()] != request.extent {
            return Err("readback extent changed from the requested primary window".into());
        }
        let png = ImageFormat::Png
            .as_image_crate_format()
            .ok_or("PNG unavailable")?;
        let pixels = image.clone().try_into_dynamic()?;
        // Validate RGB, not alpha. A black image with opaque alpha is not evidence.
        let rgb = pixels.to_rgb8();
        let [width, height] = request.extent;
        let mut bright = 0;
        let mut dark = 0;
        let mut scene = 0;
        for (x, y, pixel) in rgb.enumerate_pixels() {
            let level = pixel.0.into_iter().max().unwrap_or(0);
            if x < width / 2 && y < height / 2 {
                bright += u32::from(level >= 120);
                dark += u32::from(level <= 65);
            }
            if x >= width / 3 && x < width / 3 * 2 && y >= height / 3 && y < height / 3 * 2 {
                let [r, g, b] = pixel.0;
                scene += u32::from(b >= 45 && b > g && g > r);
            }
        }
        if bright < 16 || dark < 16 || scene < 16 {
            return Err(format!(
                "unusable RGB readback: expected HUD contrast and blue floor distinct from clear color (bright={bright}, dark={dark}, floor={scene})"
            ).into());
        }
        let mut file = BufWriter::new(File::create_new(&path)?);
        pixels.write_to(&mut file, png)?;
        file.flush()?;
        Ok(())
    };
    match write_png() {
        Ok(()) => {
            output.finished[request.index] = true;
            println!(
                "client_frame_readback kind={} screen={:?} bevy_frame={} confirmed_tick={:?} cue_id={:?} width={} height={} path={:?}",
                request.kind,
                request.mode,
                request.frame,
                request.tick,
                request.cue,
                image.width(),
                image.height(),
                path,
            );
        }
        Err(error) => {
            // A write that created any bytes cannot be retried at the same path.
            output.finished[request.index] = path.exists();
            error!(
                "client_frame_readback_error kind={} attempt={}/{} bevy_frame={} path={:?} error={error}",
                request.kind, output.attempts[request.index], MAX_ATTEMPTS, request.frame, path,
            );
        }
    }
}
