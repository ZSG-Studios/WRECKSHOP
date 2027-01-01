use super::{
    super::rendering::LaneCamera,
    FrameControlSample, Screen, ViewState,
    clock::{self, ClockTrace},
    runner_timing::RunnerTiming,
    session::Session,
};
use crate::shared::diagnostics::{
    CaptureIdentity, Frame, Link, LinkPhase, Metric, RecordStatus, Recorder, Role, Sample,
    Unavailable,
};
use bevy::{
    camera::{
        CameraOutputMode, Exposure, Hdr, MainPassResolutionOverride, RenderTarget, TonemappingPass,
    },
    diagnostic::{FrameCount, update_frame_count},
    ecs::{
        query::{QueryData, QueryItem},
        system::NonSendMarker,
    },
    prelude::*,
    render::view::{ColorGrading, DebandDither, Msaa, Tonemapping},
    window::{DisplayTarget, PresentMode, PrimaryWindow, WindowMode, WindowRef},
    winit::{WINIT_WINDOWS, WinitUpdateObservation},
};
use std::{
    env,
    path::PathBuf,
    sync::mpsc::{self, Receiver, SyncSender},
    thread,
    time::{Duration, Instant},
};

#[cfg(all(windows, debug_assertions))]
#[derive(Resource)]
pub(crate) struct OriginalScriptLoad {
    pub run: u64,
    pub session: u64,
    pub host: u64,
    pub process: u64,
    pub sha256: [u8; 32],
}
const CAPTURE_PATH: &str = "WRECKSHOP_CLIENT_CAPTURE";
const FRAME_CONTROL: &str = "WRECKSHOP_FRAME_CONTROL";
const RUN_ID: &str = "WRECKSHOP_CAPTURE_RUN_ID";
const SESSION_ID: &str = "WRECKSHOP_CAPTURE_SESSION_ID";
const PROCESS_ID: &str = "WRECKSHOP_CAPTURE_PROCESS_ID";
const FINISH_LIMIT: Duration = Duration::from_secs(5);

#[derive(Default)]
struct FrameControlCounters {
    fixed_visits: u64,
    applied_samples: u64,
    applied_cues: u64,
}

#[derive(Resource)]
pub(in crate::client) struct Capture {
    recorder: Option<Recorder>,
    handoff: SyncSender<CompletedCapture>,
    frame_control: Option<FrameControlCounters>,
    clock: Option<ClockTrace>,
    frame: u64,
    first: Option<Instant>,
    interval: Option<Duration>,
    input_sample: Option<Duration>,
    frame_row: Option<FrameRow>,
}

struct FrameRow {
    epoch: Option<u64>,
    confirmed_tick: Option<u64>,
    status: RecordStatus,
}

pub(in crate::client) struct CompletedCapture {
    recorder: Recorder,
    clock: Option<ClockTrace>,
}

impl Drop for Capture {
    fn drop(&mut self) {
        if let Some(recorder) = self.recorder.take() {
            // App::run gives the app world to the runner. Return the recorder
            // when that world is dropped, with no I/O or wait on this path.
            let _ = self.handoff.try_send(CompletedCapture {
                recorder,
                clock: self.clock.take(),
            });
        }
    }
}

pub(in crate::client) fn configure(
    app: &mut App,
    movement: bool,
    supervised: bool,
) -> Result<Option<Receiver<CompletedCapture>>, String> {
    let frame_control = env::var(FRAME_CONTROL).ok().as_deref() == Some("1");
    let capture_path = env::var_os(CAPTURE_PATH);
    #[cfg(all(windows, debug_assertions))]
    let h11 = app
        .world_mut()
        .remove_resource::<super::super::H11ClientA>();
    #[cfg(all(windows, debug_assertions))]
    if h11.is_some()
        && (!movement
            || !supervised
            || frame_control
            || capture_path.is_none()
            || env::var("WRECKSHOP_PRESENTATION_TRACE").as_deref() != Ok("1"))
    {
        return Err(
            "H11 requires a separate supervised Movement capture and presentation trace".into(),
        );
    }
    if frame_control
        && !(cfg!(debug_assertions) && movement && supervised && capture_path.is_some())
    {
        return Err(format!(
            "{FRAME_CONTROL}=1 requires a supervised debug Movement client with {CAPTURE_PATH}"
        ));
    }
    if frame_control
        && (!capture_path.as_ref().is_some_and(|path| !path.is_empty())
            || !app
                .world()
                .contains_resource::<super::super::rendering::FrameCaptureDrain>())
    {
        return Err(format!(
            "{FRAME_CONTROL}=1 requires a nonempty {CAPTURE_PATH} and an initialized frame image recorder"
        ));
    }
    let Some(path) = capture_path else {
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
    #[cfg(all(windows, debug_assertions))]
    if let Some(expected) = &h11
        && (expected.run_id != identity.run_id
            || expected.session_id != identity.session_id
            || expected.capture_process != identity.process)
    {
        return Err("H11 original client capture identity differs".into());
    }
    let path = PathBuf::from(path);
    let mut recorder = Recorder::open(&path, identity)
        .map_err(|error| format!("could not open client capture: {error}"))?;
    #[cfg(all(windows, debug_assertions))]
    if let Some(load) = app.world_mut().remove_resource::<OriginalScriptLoad>() {
        record_script_load(&mut recorder, &load, identity, h11.is_some())?;
    }
    let (handoff, receiver) = mpsc::sync_channel(1);
    let clock = movement.then(|| {
        ClockTrace::new(
            path,
            identity,
            app.world().resource::<Time<Virtual>>().relative_speed(),
        )
    });
    app.insert_resource(Capture {
        recorder: Some(recorder),
        handoff,
        frame_control: frame_control.then(FrameControlCounters::default),
        clock,
        frame: 0,
        first: None,
        interval: None,
        input_sample: None,
        frame_row: None,
    })
    .add_systems(First, begin)
    .add_systems(Last, sample_frame.in_set(FrameCaptureSampleSet));
    if frame_control {
        install_frame_control(app);
        app.add_systems(First, refuse_unfit_frame_control_display);
    }
    if movement {
        clock::install(app);
    }
    #[cfg(all(windows, debug_assertions))]
    if h11.is_some() && !app.world_mut().resource_mut::<Capture>().enable_h11() {
        return Err("H11 client capture unavailable".into());
    }
    Ok(Some(receiver))
}

/// The supplied script load must belong to this capture and reach its file.
#[cfg(all(windows, debug_assertions))]
fn record_script_load(
    recorder: &mut Recorder,
    load: &OriginalScriptLoad,
    identity: CaptureIdentity,
    h11_selected: bool,
) -> Result<(), String> {
    if load.run != identity.run_id
        || load.session != identity.session_id
        || load.process != identity.process
        || load.host == 0
        || h11_selected
    {
        return Err("client script load differs from its capture identity".into());
    }
    match recorder.record(Sample::D29ScriptLoaded {
        host_process: load.host,
        sha256: load.sha256,
    }) {
        RecordStatus::Queued => Ok(()),
        RecordStatus::Dropped | RecordStatus::WriterClosed => {
            Err("client script load was not recorded".into())
        }
    }
}

fn read_id(name: &str) -> Result<u64, String> {
    env::var(name)
        .ok()
        .and_then(|value| value.parse::<u64>().ok())
        .filter(|&value| value != 0)
        .ok_or_else(|| format!("{name} must be a positive integer"))
}

pub(in crate::client) fn finish(receiver: Receiver<CompletedCapture>) -> Result<(), String> {
    let CompletedCapture { recorder, clock } = receiver
        .try_recv()
        .map_err(|_| "client app did not return its capture on shutdown".to_owned())?;
    let (result, finished) = mpsc::sync_channel(1);
    let (clock_result, clock_finished) = mpsc::sync_channel(1);
    let have_clock = clock.is_some();
    thread::Builder::new()
        .name("wreckshop-client-capture-finish".into())
        .spawn(move || {
            let _ = result.send(recorder.finish());
            if let Some(clock) = clock {
                let _ = clock_result.send(clock.finish());
            }
        })
        .map_err(|error| format!("could not start client capture flush: {error}"))?;
    let wait_started = Instant::now();
    let pf1_result = match finished.recv_timeout(FINISH_LIMIT) {
        Ok(result) => result.map_err(|error| format!("client capture flush failed: {error}")),
        Err(mpsc::RecvTimeoutError::Timeout) => {
            Err("client capture flush timed out after five seconds".into())
        }
        Err(mpsc::RecvTimeoutError::Disconnected) => {
            Err("client capture flush did not report completion".into())
        }
    };
    let clock_result = if have_clock {
        let remaining = FINISH_LIMIT.saturating_sub(wait_started.elapsed());
        match clock_finished.recv_timeout(remaining) {
            Ok(result) => result.map_err(|error| format!("client clock trace failed: {error}")),
            Err(error) => Err(format!("client clock trace did not finish: {error}")),
        }
    } else {
        Ok(())
    };
    match (pf1_result, clock_result) {
        (Err(pf1), Err(clock)) => Err(format!("{pf1}. {clock}")),
        (pf1, clock) => pf1.and(clock),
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
    capture.frame_row = None;
    if let Some(counters) = &mut capture.frame_control {
        *counters = FrameControlCounters::default();
    }
}

/// Orders observers after the current PF1 frame record attempt.
#[derive(SystemSet, Clone, Copy, Debug, Eq, PartialEq, Hash)]
pub(in crate::client) struct FrameCaptureSampleSet;

/// Orders current-frame observers after the app sample has been published.
#[derive(SystemSet, Clone, Copy, Debug, Eq, PartialEq, Hash)]
pub(in crate::client) struct FrameControlSampleSet;

fn install_frame_control(app: &mut App) {
    app.init_resource::<WinitUpdateObservation>()
        .init_resource::<RunnerTiming>()
        .add_systems(FixedFirst, count_frame_control_fixed_visit)
        .add_systems(
            Last,
            publish_frame_control
                .after(update_frame_count)
                .in_set(FrameControlSampleSet),
        );
}
fn count_frame_control_fixed_visit(mut capture: ResMut<Capture>) {
    if let Some(counters) = &mut capture.frame_control {
        counters.fixed_visits += 1;
    }
}

fn publish_frame_control(
    mut commands: Commands,
    bevy_frame: Res<FrameCount>,
    capture: Res<Capture>,
    view: Res<ViewState>,
    session: Res<Session>,
    runner: Option<Res<WinitUpdateObservation>>,
    primary: Query<Entity, With<PrimaryWindow>>,
    mut runner_timing: ResMut<RunnerTiming>,
) {
    let Some(counters) = &capture.frame_control else {
        return;
    };
    runner_timing.observe(
        bevy_frame.0,
        capture.frame,
        runner.as_deref(),
        primary.single().ok(),
    );
    let movement = view.screen == Screen::Movement;
    commands.insert_resource(FrameControlSample {
        bevy_frame: bevy_frame.0,
        pf1_frame: capture.frame,
        fixed_visits: counters.fixed_visits,
        applied_samples: counters.applied_samples,
        applied_cues: counters.applied_cues,
        epoch: if movement { session.epoch } else { None },
        confirmed: if movement { view.confirmed } else { None },
    });
}

impl Capture {
    #[cfg(all(windows, debug_assertions))]
    pub(in crate::client) fn enable_h11(&mut self) -> bool {
        let Some(recorder) = self.recorder.as_mut() else {
            return false;
        };
        recorder.h11_enabled = true;
        true
    }

    pub(in crate::client) fn h11_extract(&self) -> Option<i64> {
        #[cfg(all(windows, debug_assertions))]
        if self.recorder.as_ref()?.h11_enabled {
            return crate::shared::diagnostics::h11_qpc();
        }
        None
    }

    pub(in crate::client) fn render_frame_key(
        &self,
        epoch: u64,
        confirmed_tick: u64,
    ) -> Option<(u64, &'static str)> {
        let row = self.frame_row.as_ref()?;
        if row.epoch != Some(epoch) || row.confirmed_tick != Some(confirmed_tick) {
            return None;
        }
        let status = match row.status {
            RecordStatus::Queued => "queued",
            RecordStatus::Dropped => "dropped",
            RecordStatus::WriterClosed => "writer_closed",
        };
        Some((self.frame, status))
    }
    pub(super) fn clock_trace(&mut self) -> Option<&mut ClockTrace> {
        self.clock.as_mut()
    }

    pub(super) fn clock_sample(&self) -> Option<(u64, u64)> {
        let recorder = self.recorder.as_ref()?;
        Some((self.frame, recorder.elapsed().as_nanos().try_into().ok()?))
    }
    pub(super) fn input(&mut self, epoch: u64, sequence: u64, target_tick: u64) {
        if self.input_sample.is_none()
            && let Some(recorder) = self.recorder.as_ref()
        {
            self.input_sample = Some(recorder.elapsed());
        }
        self.link(LinkPhase::Input, epoch, Some(sequence), target_tick);
    }

    pub(super) fn confirmed(&mut self, epoch: u64, tick: u64) {
        if let Some(counters) = &mut self.frame_control {
            counters.applied_samples += 1;
        }
        self.link(LinkPhase::ClientConfirmed, epoch, None, tick);
    }

    pub(super) fn applied_cue(&mut self) {
        if let Some(counters) = &mut self.frame_control {
            counters.applied_cues += 1;
        }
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

    #[cfg(all(windows, debug_assertions))]
    pub(super) fn game_peer_connected(&mut self, local_entity: u64, local_id: u64) {
        self.record(Sample::GamePeerConnected {
            local_entity,
            local_id,
        });
    }
    #[cfg(all(windows, debug_assertions))]
    pub(super) fn game_peer_ambiguous(&mut self) {
        self.record(Sample::GamePeerAmbiguous);
    }
    fn record(&mut self, sample: Sample) {
        if let Some(recorder) = self.recorder.as_mut() {
            // The recorder keeps a count of all attempts, including dropped samples.
            recorder.record(sample);
        }
    }
}

/// Two frames without a 60 Hz fixed step need a paced display above 120 Hz.
fn frame_control_display_refusal(millihertz: Option<u32>) -> Option<&'static str> {
    match millihertz {
        None => Some("display_refresh_unknown"),
        Some(rate) if rate <= 120_000 => Some("display_refresh_not_above_120_hz"),
        Some(_) => None,
    }
}

fn refuse_unfit_frame_control_display(
    window: Query<Entity, With<PrimaryWindow>>,
    view: Res<ViewState>,
    mut judged: Local<bool>,
    mut exit: MessageWriter<AppExit>,
    _main_thread: NonSendMarker,
) {
    if *judged {
        return;
    }
    let millihertz = window.single().ok().and_then(|window| {
        WINIT_WINDOWS.with_borrow(|windows| {
            windows
                .get_window(window)?
                .current_monitor()?
                .refresh_rate_millihertz()
                .filter(|&value| value > 0)
        })
    });
    // An unknown rate may still arrive, until the first confirmed Movement frame.
    // Candidates are counted from that frame on.
    if millihertz.is_none() && !(view.screen == Screen::Movement && view.confirmed.is_some()) {
        return;
    }
    *judged = true;
    if let Some(reason) = frame_control_display_refusal(millihertz) {
        eprintln!("client_frame_control_refused reason={reason} millihertz={millihertz:?}");
        exit.write(AppExit::error());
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
    // The held-frame diagnostic is never a quality or performance profile.
    let profile = quality_profile(&lane, window, display, render_extent, output)
        .filter(|_| capture.frame_control.is_none());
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
    let epoch = sample.epoch;
    let confirmed_tick = sample.confirmed_tick;
    capture.frame_row = capture.recorder.as_mut().map(|recorder| FrameRow {
        epoch,
        confirmed_tick,
        status: recorder.record(Sample::Frame(sample)),
    });
}

fn measured<T>(value: Option<T>) -> Metric<T> {
    value.map_or(
        Metric::Unavailable(Unavailable::NotSampled),
        Metric::Measured,
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shared::networking::ConfirmedState;
    use bevy::{
        diagnostic::FrameCountPlugin,
        time::{TimePlugin, TimeUpdateStrategy},
    };

    #[derive(Resource, Default)]
    struct AppliedEvents {
        samples: u64,
        cues: u64,
    }

    #[derive(Resource, Default)]
    struct ObservedFrames(Vec<FrameControlSample>);

    fn initial_view(confirmed: ConfirmedState) -> ViewState {
        ViewState {
            screen: Screen::Movement,
            confirmed: Some(confirmed),
            ..Default::default()
        }
    }

    include!("cases/capture/frame_control_last_reader_sees_current_sample_and_reset_counts.rs");

    include!("cases/capture/a_failed_clock_trace_fails_the_capture.rs");

    include!("cases/capture/frame_control_refuses_an_unfit_display.rs");

    #[cfg(all(windows, debug_assertions))]
    include!("cases/capture/a_foreign_script_load_is_refused.rs");

    fn update_frame(app: &mut App, duration_ms: u64, samples: u64, cues: u64) {
        *app.world_mut().resource_mut::<TimeUpdateStrategy>() =
            TimeUpdateStrategy::ManualDuration(Duration::from_millis(duration_ms));
        *app.world_mut().resource_mut::<AppliedEvents>() = AppliedEvents { samples, cues };
        app.update();
    }

    fn record_fixture_applications(events: Res<AppliedEvents>, mut capture: ResMut<Capture>) {
        for _ in 0..events.samples {
            capture.confirmed(8, 30);
        }
        for _ in 0..events.cues {
            capture.applied_cue();
        }
    }

    fn assert_current_sample(
        frame: Res<FrameCount>,
        sample: Res<FrameControlSample>,
        mut observed: ResMut<ObservedFrames>,
    ) {
        assert_eq!(sample.bevy_frame, frame.0);
        observed.0.push(*sample);
    }
}
