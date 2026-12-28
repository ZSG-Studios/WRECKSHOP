use super::{super::rendering::LaneCamera, session::Session};
use crate::shared::diagnostics::{
    CaptureIdentity, Frame, Link, LinkPhase, Metric, Recorder, Role, Sample, Unavailable,
};
use bevy::{
    camera::{
        CameraOutputMode, Exposure, Hdr, MainPassResolutionOverride, RenderTarget, TonemappingPass,
    },
    ecs::{
        query::{QueryData, QueryItem},
        system::NonSendMarker,
    },
    prelude::*,
    render::view::{ColorGrading, DebandDither, Msaa, Tonemapping},
    window::{DisplayTarget, PresentMode, PrimaryWindow, WindowMode, WindowRef},
    winit::WINIT_WINDOWS,
};
use std::{
    env,
    path::PathBuf,
    sync::mpsc::{self, Receiver, SyncSender},
    thread,
    time::{Duration, Instant},
};

const CAPTURE_PATH: &str = "WRECKSHOP_CLIENT_CAPTURE";
const RUN_ID: &str = "WRECKSHOP_CAPTURE_RUN_ID";
const SESSION_ID: &str = "WRECKSHOP_CAPTURE_SESSION_ID";
const PROCESS_ID: &str = "WRECKSHOP_CAPTURE_PROCESS_ID";
const FINISH_LIMIT: Duration = Duration::from_secs(5);

#[derive(Resource)]
pub(super) struct Capture {
    recorder: Option<Recorder>,
    handoff: SyncSender<Recorder>,
    frame: u64,
    first: Option<Instant>,
    interval: Option<Duration>,
    input_sample: Option<Duration>,
}

impl Drop for Capture {
    fn drop(&mut self) {
        if let Some(recorder) = self.recorder.take() {
            // App::run gives the app world to the runner. Return the recorder
            // when that world is dropped, with no I/O or wait on this path.
            let _ = self.handoff.try_send(recorder);
        }
    }
}

pub(in crate::client) fn configure(app: &mut App) -> Result<Option<Receiver<Recorder>>, String> {
    let Some(path) = env::var_os(CAPTURE_PATH) else {
        if [RUN_ID, SESSION_ID, PROCESS_ID]
            .iter()
            .any(|name| env::var_os(name).is_some())
        {
            return Err(format!("{CAPTURE_PATH} is required for client capture"));
        }
        return Ok(None);
    };
    let identity = CaptureIdentity {
        run_id: read_id(RUN_ID)?,
        session_id: read_id(SESSION_ID)?,
        process: read_id(PROCESS_ID)?,
        role: Role::Client,
    };
    let recorder = Recorder::open(&PathBuf::from(path), identity)
        .map_err(|error| format!("could not open client capture: {error}"))?;
    let (handoff, receiver) = mpsc::sync_channel(1);
    app.insert_resource(Capture {
        recorder: Some(recorder),
        handoff,
        frame: 0,
        first: None,
        interval: None,
        input_sample: None,
    })
    .add_systems(First, begin)
    .add_systems(Last, sample_frame);
    Ok(Some(receiver))
}

fn read_id(name: &str) -> Result<u64, String> {
    env::var(name)
        .ok()
        .and_then(|value| value.parse::<u64>().ok())
        .filter(|&value| value != 0)
        .ok_or_else(|| format!("{name} must be a positive integer"))
}

pub(in crate::client) fn finish(receiver: Receiver<Recorder>) -> Result<(), String> {
    let recorder = receiver
        .try_recv()
        .map_err(|_| "client app did not return its capture on shutdown".to_owned())?;
    let (result, finished) = mpsc::sync_channel(1);
    thread::Builder::new()
        .name("wreckshop-client-capture-finish".into())
        .spawn(move || {
            let _ = result.send(recorder.finish());
        })
        .map_err(|error| format!("could not start client capture flush: {error}"))?;
    match finished.recv_timeout(FINISH_LIMIT) {
        Ok(result) => result.map_err(|error| format!("client capture flush failed: {error}")),
        Err(mpsc::RecvTimeoutError::Timeout) => {
            Err("client capture flush timed out after five seconds".into())
        }
        Err(mpsc::RecvTimeoutError::Disconnected) => {
            Err("client capture flush did not report completion".into())
        }
    }
}

fn begin(mut capture: ResMut<Capture>) {
    let now = Instant::now();
    capture.interval = capture
        .first
        .replace(now)
        .map(|previous| now.duration_since(previous));
    capture.frame += 1;
    capture.input_sample = None;
}

impl Capture {
    pub(super) fn input(&mut self, epoch: u64, sequence: u64, target_tick: u64) {
        if self.input_sample.is_none()
            && let Some(recorder) = self.recorder.as_ref()
        {
            self.input_sample = Some(recorder.elapsed());
        }
        self.link(LinkPhase::Input, epoch, Some(sequence), target_tick);
    }

    pub(super) fn confirmed(&mut self, epoch: u64, tick: u64) {
        self.link(LinkPhase::ClientConfirmed, epoch, None, tick);
    }

    fn link(&mut self, phase: LinkPhase, epoch: u64, input_sequence: Option<u64>, tick: u64) {
        self.record(Sample::Link(Link {
            phase,
            epoch: Some(epoch),
            input_sequence,
            request_id: None,
            tick: Some(tick),
            frame: self.first.map(|_| self.frame),
        }));
    }

    fn record(&mut self, sample: Sample) {
        if let Some(recorder) = self.recorder.as_mut() {
            // The recorder keeps a count of all attempts, including dropped samples.
            recorder.record(sample);
        }
    }
}

#[derive(QueryData)]
struct LaneCameraSettings {
    camera: &'static Camera,
    target: &'static RenderTarget,
    projection: &'static Projection,
    msaa: Option<&'static Msaa>,
    tonemapping: Option<&'static Tonemapping>,
    deband: Option<&'static DebandDither>,
    exposure: Option<&'static Exposure>,
    grading: Option<&'static ColorGrading>,
    resolution_override: Option<&'static MainPassResolutionOverride>,
    hdr: Has<Hdr>,
    tonemapping_pass: Has<TonemappingPass>,
}

/// PF1 profile 1 is the native Stage 1 lane configuration: a windowed SDR
/// primary window with default display luminance, configured FIFO, a full
/// native viewport, unblended
/// camera output, 52° vertical perspective, 0.1–1000 m clipping and the
/// standard near clip plane. Camera settings are 4× MSAA, TonyMcMapface
/// with deband dithering, default exposure and color grading, no HDR
/// intermediate or separate tonemapping pass, and no render-size override.
/// Other settings are unclassified. Width, height and OS refresh are separate
/// fields. This identifies applied main-world settings, not GPU completion.
fn quality_profile(
    lane: &QueryItem<'_, '_, LaneCameraSettings>,
    window: &Window,
    display: &DisplayTarget,
    native_extent: Option<[u32; 2]>,
    output: [u32; 2],
) -> Option<u32> {
    let Projection::Perspective(lens) = lane.projection else {
        return None;
    };
    let default_lens = PerspectiveProjection::default();
    let supported = matches!(window.mode, WindowMode::Windowed)
        && window.present_mode == PresentMode::Fifo
        && !display.hdr
        && display.color_space_override.is_none()
        && display.paper_white_nits.is_none()
        && display.peak_luminance_nits.is_none()
        && display.min_luminance_nits.is_none()
        && lane.camera.viewport.is_none()
        && lane
            .camera
            .physical_target_size()
            .map(|size| size.to_array())
            == Some(output)
        && native_extent == Some(output)
        && matches!(
            lane.camera.output_mode,
            CameraOutputMode::Write {
                blend_state: None,
                ..
            }
        )
        && lens.fov == 52.0_f32.to_radians()
        && lens.near == default_lens.near
        && lens.far == default_lens.far
        && lens.near_clip_plane == default_lens.near_clip_plane
        && lane.msaa == Some(&Msaa::Sample4)
        && lane.tonemapping == Some(&Tonemapping::TonyMcMapface)
        && lane.deband == Some(&DebandDither::Enabled)
        && lane
            .exposure
            .is_some_and(|value| value.ev100 == Exposure::default().ev100)
        && lane
            .grading
            .is_some_and(|value| value == &ColorGrading::default())
        && !lane.hdr
        && !lane.tonemapping_pass;
    supported.then_some(1)
}

fn sample_frame(
    mut capture: ResMut<Capture>,
    session: Res<Session>,
    camera: Query<LaneCameraSettings, With<LaneCamera>>,
    window: Query<(Entity, &Window, &DisplayTarget), With<PrimaryWindow>>,
    _main_thread: NonSendMarker,
) {
    let (Ok(lane), Ok((window_entity, window, display))) = (camera.single(), window.single())
    else {
        return;
    };
    if !matches!(lane.target, RenderTarget::Window(WindowRef::Primary)) {
        return;
    }
    let output = [window.physical_width(), window.physical_height()];
    if !lane.camera.is_active || output.contains(&0) {
        return;
    }
    let cpu_time = capture.first.map(|started| started.elapsed());
    let render_extent = if lane.resolution_override.is_none() {
        lane.camera
            .physical_viewport_size()
            .map(|extent| extent.to_array())
    } else {
        None
    };
    let profile = quality_profile(&lane, window, display, render_extent, output);
    // Query the active Winit window rather than using the OS primary monitor
    // or the refresh value from Bevy's cached monitor enumeration.
    let display_millihz = WINIT_WINDOWS.with_borrow(|windows| {
        windows
            .get_window(window_entity)?
            .current_monitor()?
            .refresh_rate_millihertz()
            .filter(|&value| value > 0)
    });
    let sample = Frame {
        frame: capture.frame,
        epoch: session.epoch,
        confirmed_tick: session.confirmed_tick(),
        app_interval: measured(capture.interval),
        cpu_time: measured(cpu_time),
        input_sample: measured(capture.input_sample),
        render_extent: measured(render_extent),
        output_extent: Metric::Measured(output),
        quality_profile: profile.map_or(
            Metric::Unavailable(Unavailable::Unsupported),
            Metric::Measured,
        ),
        present_interval: Metric::Unavailable(Unavailable::NotSampled),
        gpu_time: Metric::Unavailable(Unavailable::NotSampled),
        display_millihz: measured(display_millihz),
        input_to_visible: Metric::Unavailable(Unavailable::NotSampled),
    };
    capture.record(Sample::Frame(sample));
}

fn measured<T>(value: Option<T>) -> Metric<T> {
    value.map_or(
        Metric::Unavailable(Unavailable::NotSampled),
        Metric::Measured,
    )
}
