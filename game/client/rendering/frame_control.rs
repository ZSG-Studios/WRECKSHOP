//! One supervised debug client can record a bounded render-control witness.

use std::{
    sync::{
        Arc, OnceLock,
        atomic::{AtomicUsize, Ordering},
    },
    time::{Duration, Instant},
};

use bevy::{
    diagnostic::FrameCount,
    prelude::*,
    render::{
        Extract, ExtractSchedule, Render, RenderSystems, renderer::render_system,
        view::window::ExtractedWindow,
    },
    window::PrimaryWindow,
    winit::{UpdateMode, WinitSettings},
};

use super::{
    super::play::{FrameControlSample, ViewState},
    screenshot::RequestedFrame,
};

const WARM_EXTRACTIONS: usize = 120;
const LAST_CANDIDATE: usize = 360;
const MAX_PAIRS: usize = 4;
const FIRST_KINDS: [&str; MAX_PAIRS] = [
    "control-01-first",
    "control-02-first",
    "control-03-first",
    "control-04-first",
];
const SECOND_KINDS: [&str; MAX_PAIRS] = [
    "control-01-second",
    "control-02-second",
    "control-03-second",
    "control-04-second",
];
const HOLD: Duration = Duration::from_millis(100);

#[derive(Clone, Copy)]
pub(super) enum ControlImage {
    Stall,
    First(usize),
    Second(usize),
}

impl ControlImage {
    pub(super) fn kind(self) -> &'static str {
        match self {
            Self::Stall => "control-stall",
            Self::First(pair) => FIRST_KINDS[pair],
            Self::Second(pair) => SECOND_KINDS[pair],
        }
    }
}

#[derive(Clone, Copy)]
pub(super) struct Sample {
    app: FrameControlSample,
    cue: Option<u64>,
}

impl Sample {
    pub(super) fn current(app: FrameControlSample, frame: u32, cue: Option<u64>) -> Option<Self> {
        (app.bevy_frame == frame && app.epoch.is_some() && app.confirmed.is_some())
            .then_some(Self { app, cue })
    }

    fn follows_unchanged(self, previous: Self) -> bool {
        previous.app.bevy_frame.checked_add(1) == Some(self.app.bevy_frame)
            && previous.app.pf1_frame.checked_add(1) == Some(self.app.pf1_frame)
            && previous.app.epoch == self.app.epoch
            && previous.app.confirmed == self.app.confirmed
            && previous.cue == self.cue
            && self.app.fixed_visits == 0
            && self.app.applied_samples == 0
            && self.app.applied_cues == 0
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct FrameKey {
    bevy: u32,
    pf1: u64,
    epoch: Option<u64>,
}

impl From<Sample> for FrameKey {
    fn from(sample: Sample) -> Self {
        Self {
            bevy: sample.app.bevy_frame,
            pf1: sample.app.pf1_frame,
            epoch: sample.app.epoch,
        }
    }
}

#[derive(Resource, Default)]
pub(super) struct Control {
    extracted: ExtractionCount,
    held_render: HeldRender,
    previous: Option<Sample>,
    stall_frame: Option<FrameKey>,
    successor_seen: bool,
    first: Option<Sample>,
    pairs_started: usize,
    selected: bool,
    finished: bool,
    cutoff_extraction: Option<usize>,
}

impl Control {
    pub(super) fn record(&mut self, current: Option<Sample>) -> Option<Sample> {
        if let (Some(held), Some(current)) = (self.stall_frame, current.map(FrameKey::from))
            && held.bevy.checked_add(1) == Some(current.bevy)
            && held.pf1.checked_add(1) == Some(current.pf1)
            && held.epoch == current.epoch
        {
            self.successor_seen = true;
        }
        std::mem::replace(&mut self.previous, current)
    }

    pub(super) fn select(
        &mut self,
        previous: Option<Sample>,
        current: Option<Sample>,
    ) -> Option<ControlImage> {
        let count = self.extracted.0.load(Ordering::Acquire);
        if !(WARM_EXTRACTIONS..LAST_CANDIDATE).contains(&count) || self.selected {
            return None;
        }
        let current = current?;
        let Some(stall) = self.stall_frame else {
            self.stall_frame = Some(current.into());
            return Some(ControlImage::Stall);
        };
        if self.held_render.0.get() != Some(&stall)
            || !self.successor_seen
            || stall.epoch != current.app.epoch
            || !stall
                .bevy
                .checked_add(2)
                .is_some_and(|earliest| current.app.bevy_frame >= earliest)
            || !stall
                .pf1
                .checked_add(2)
                .is_some_and(|earliest| current.app.pf1_frame >= earliest)
        {
            return None;
        }
        if let Some(first) = self.first {
            if current.follows_unchanged(first) {
                self.first = None;
                self.selected = true;
                self.log_pair(first, current.app.bevy_frame, "selected", "unchanged");
                return Some(ControlImage::Second(self.pairs_started - 1));
            }
            return None;
        }
        if self.pairs_started < MAX_PAIRS
            && previous.is_some_and(|sample| current.follows_unchanged(sample))
        {
            self.first = Some(current);
            self.pairs_started += 1;
            return Some(ControlImage::First(self.pairs_started - 1));
        }
        None
    }

    pub(super) fn cutoff_extraction(&self) -> Option<usize> {
        self.cutoff_extraction
    }

    pub(super) fn end_update(&mut self, frame: u32) -> bool {
        if self.finished {
            return false;
        }
        let extraction = self.extracted.0.load(Ordering::Acquire);
        let cutoff = extraction >= LAST_CANDIDATE;
        self.cutoff_extraction = (cutoff && !self.selected).then_some(extraction);
        if let Some(first) = self.first
            && first.app.bevy_frame != frame
        {
            self.first = None;
            let reason = if cutoff {
                "extraction_cutoff"
            } else {
                "next_frame_ineligible"
            };
            self.log_pair(first, frame, "rejected", reason);
        }
        self.finished =
            self.selected || cutoff || (self.pairs_started == MAX_PAIRS && self.first.is_none());
        if self.finished {
            let status = if self.selected {
                "selected"
            } else {
                "exhausted"
            };
            println!(
                "client_frame_control_search status={status} pairs_started={} extraction={extraction}",
                self.pairs_started,
            );
        }
        self.finished
    }

    fn log_pair(&self, first: Sample, next_frame: u32, status: &str, reason: &str) {
        println!(
            "client_frame_control_candidate pair={:02} status={status} first_frame={} next_frame={next_frame} reason={reason}",
            self.pairs_started, first.app.bevy_frame,
        );
    }
}

#[derive(Clone, Default, Resource)]
struct ExtractionCount(Arc<AtomicUsize>);

#[derive(Clone, Default, Resource)]
struct HeldRender(Arc<OnceLock<FrameKey>>);

#[derive(Resource, Default)]
struct Extracted {
    sample: Option<Sample>,
    image: Option<ControlImage>,
    extent: Option<[u32; 2]>,
    cadence: Option<(bool, bool)>,
    held: Option<FrameKey>,
}

pub(super) fn install(render: &mut SubApp) -> Option<Control> {
    if !cfg!(debug_assertions)
        || !std::env::var("WRECKSHOP_FRAME_CONTROL").is_ok_and(|value| value == "1")
    {
        return None;
    }
    let control = Control::default();
    render
        .insert_resource(control.extracted.clone())
        .insert_resource(control.held_render.clone())
        .init_resource::<Extracted>()
        .add_systems(ExtractSchedule, extract)
        .add_systems(
            Render,
            (
                observe.in_set(RenderSystems::Render).before(render_system),
                publish_held_render
                    .after(RenderSystems::Render)
                    .before(RenderSystems::Cleanup),
            ),
        );
    Some(control)
}

fn extract(
    mut commands: Commands,
    frame: Extract<Res<FrameCount>>,
    view: Extract<Res<ViewState>>,
    sample: Extract<Option<Res<FrameControlSample>>>,
    requests: Extract<Query<&RequestedFrame>>,
    windows: Extract<Query<&Window>>,
    settings: Extract<Res<WinitSettings>>,
) {
    let sample = sample
        .as_ref()
        .and_then(|sample| Sample::current(**sample, frame.0, view.cue_id));
    let request = requests
        .iter()
        .find(|request| request.readback.frame == frame.0);
    let focused = windows.iter().any(|window| window.focused);
    let cadence = Some((
        focused,
        settings.update_mode(focused) == UpdateMode::Continuous,
    ));
    commands.insert_resource(Extracted {
        sample,
        image: request.and_then(|request| request.control),
        extent: request.map(|request| request.readback.extent),
        cadence,
        held: None,
    });
}

fn observe(
    mut extracted: ResMut<Extracted>,
    count: Res<ExtractionCount>,
    mut origin: Local<Option<Instant>>,
    mut held: Local<bool>,
    mut last_frame: Local<Option<u32>>,
    mut last_cadence: Local<Option<(bool, bool)>>,
    window: Query<&ExtractedWindow, With<PrimaryWindow>>,
) {
    let Some(sample) = extracted.sample else {
        return;
    };
    let app = sample.app;
    let previous_count = count.0.load(Ordering::Relaxed);
    if *last_frame == Some(app.bevy_frame) || previous_count >= LAST_CANDIDATE + 4 {
        return;
    }
    *last_frame = Some(app.bevy_frame);
    let extraction = previous_count + 1;
    count.0.store(extraction, Ordering::Release);
    let image = extracted.image.map(ControlImage::kind);
    if let Some((focused, continuous)) = extracted.cadence
        && (*last_cadence != extracted.cadence || image.is_some())
    {
        println!(
            "client_frame_control_cadence bevy_frame={} pf1_frame={} focused={focused} policy={}",
            app.bevy_frame,
            app.pf1_frame,
            if continuous { "continuous" } else { "reactive" },
        );
        *last_cadence = extracted.cadence;
    }
    if image.is_some()
        && let Ok(window) = window.single()
    {
        let surface = format!(
            "bevy_frame={} pf1_frame={} requested={:?} width={} height={} acquired={}",
            app.bevy_frame,
            app.pf1_frame,
            window.present_mode,
            window.physical_width,
            window.physical_height,
            window.swap_chain_texture.is_some(),
        );
        println!("client_frame_control_surface {surface}");
        // Same stream as the wgpu surface configuration, including any resize.
        eprintln!(
            "wreckshop::client::rendering::frame_control: client_frame_control_surface_join {surface}"
        );
    }
    if extraction >= WARM_EXTRACTIONS - 1 {
        println!(
            "client_frame_control_sample extraction={extraction} bevy_frame={} pf1_frame={} fixed_visits={} applied_samples={} applied_cues={} epoch={:?} confirmed={:?} cue_id={:?} image={image:?}",
            app.bevy_frame,
            app.pf1_frame,
            app.fixed_visits,
            app.applied_samples,
            app.applied_cues,
            app.epoch,
            app.confirmed,
            sample.cue,
        );
    }
    if matches!(extracted.image, Some(ControlImage::Stall))
        && !*held
        && extraction > WARM_EXTRACTIONS
    {
        *held = true;
        let origin = origin.get_or_insert_with(Instant::now);
        let began = origin.elapsed();
        println!(
            "client_frame_control_hold phase=begin bevy_frame={} pf1_frame={} local_ns={} epoch={:?} tick={:?} requested_ms=100",
            app.bevy_frame,
            app.pf1_frame,
            began.as_nanos(),
            app.epoch,
            app.confirmed.map(|state| state.tick),
        );
        let start = Instant::now();
        std::thread::sleep(HOLD);
        let measured = start.elapsed();
        println!(
            "client_frame_control_hold phase=end bevy_frame={} pf1_frame={} local_ns={} measured_ns={} epoch={:?} tick={:?}",
            app.bevy_frame,
            app.pf1_frame,
            origin.elapsed().as_nanos(),
            measured.as_nanos(),
            app.epoch,
            app.confirmed.map(|state| state.tick),
        );
        if measured >= HOLD
            && window.single().is_ok_and(|window| {
                window.swap_chain_texture.is_some()
                    && extracted.extent == Some([window.physical_width, window.physical_height])
            })
        {
            extracted.held = Some(sample.into());
        }
    }
}

fn publish_held_render(mut extracted: ResMut<Extracted>, held: Res<HeldRender>) {
    if let Some(key) = extracted.held.take()
        && held.0.get().is_none()
    {
        let FrameKey {
            bevy: bevy_frame,
            pf1: pf1_frame,
            ..
        } = key;
        println!(
            "client_frame_control_stall_render_complete bevy_frame={bevy_frame} pf1_frame={pf1_frame}"
        );
        let _ = held.0.set(key);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shared::networking::ConfirmedState;

    fn sample(frame: u32) -> Sample {
        let app = FrameControlSample {
            bevy_frame: frame,
            pf1_frame: u64::from(frame),
            fixed_visits: 0,
            applied_samples: 0,
            applied_cues: 0,
            epoch: Some(1),
            confirmed: Some(ConfirmedState {
                tick: 300,
                body_id: 1,
                position_mm: [0; 3],
                owner: None,
                revision: 1,
                contacts: 0,
            }),
        };
        Sample::current(app, frame, None).unwrap()
    }

    fn held_control() -> Control {
        let mut control = Control::default();
        control
            .extracted
            .0
            .store(WARM_EXTRACTIONS, Ordering::Relaxed);
        assert!(matches!(
            control.select(None, Some(sample(200))),
            Some(ControlImage::Stall)
        ));
        control
    }

    #[test]
    fn candidates_wait_for_matching_hold_completion_and_successor() {
        let mut missing = held_control();
        missing.held_render.0.set(sample(200).into()).unwrap();
        missing.record(None);
        missing.record(Some(sample(202)));
        let previous = missing.record(Some(sample(203)));
        assert!(missing.select(previous, Some(sample(203))).is_none());
        assert_eq!(missing.pairs_started, 0);

        let mut wrong = held_control();
        let mut wrong_successor = sample(201);
        wrong_successor.app.pf1_frame = 202;
        wrong.record(Some(wrong_successor));
        assert!(!wrong.successor_seen);
        wrong
            .held_render
            .0
            .set(FrameKey {
                pf1: 199,
                ..sample(200).into()
            })
            .unwrap();
        wrong.record(Some(sample(201)));
        let previous = wrong.record(Some(sample(202)));
        assert!(wrong.select(previous, Some(sample(202))).is_none());
        assert_eq!(wrong.pairs_started, 0);

        let mut control = held_control();
        control.record(Some(sample(201)));
        assert!(
            control
                .select(Some(sample(201)), Some(sample(202)))
                .is_none()
        );
        control.held_render.0.set(sample(200).into()).unwrap();
        assert!(
            control
                .select(Some(sample(200)), Some(sample(201)))
                .is_none()
        );
        assert_eq!(control.pairs_started, 0);
        assert!(matches!(
            control.select(Some(sample(201)), Some(sample(202))),
            Some(ControlImage::First(0))
        ));
        assert!(matches!(
            control.select(Some(sample(202)), Some(sample(203))),
            Some(ControlImage::Second(0))
        ));
    }

    #[test]
    fn hold_completion_preserves_strict_pair_eligibility() {
        let mut control = held_control();
        control.held_render.0.set(sample(200).into()).unwrap();
        control.record(Some(sample(201)));
        assert!(matches!(
            control.select(Some(sample(201)), Some(sample(202))),
            Some(ControlImage::First(0))
        ));
        let mut fixed = sample(203);
        fixed.app.fixed_visits = 1;
        assert!(control.select(Some(sample(202)), Some(fixed)).is_none());
        assert!(!control.end_update(203));
        assert_eq!(control.pairs_started, 1);
        assert!(control.first.is_none());
        assert!(!control.selected);

        // The diagnostic observes the frozen boundary without admitting another request.
        control.extracted.0.store(359, Ordering::Relaxed);
        assert!(!control.end_update(204));
        assert_eq!(control.cutoff_extraction(), None);
        control.extracted.0.store(360, Ordering::Relaxed);
        assert!(
            control
                .select(Some(sample(204)), Some(sample(205)))
                .is_none()
        );
        assert!(control.end_update(205));
        assert_eq!(control.cutoff_extraction(), Some(360));
        assert_eq!(control.pairs_started, 1);
        assert!(!control.end_update(206));

        // A second capture selected at 359 wins even if extraction reaches 360
        // before end_update observes the same app frame.
        let mut control = held_control();
        control.held_render.0.set(sample(200).into()).unwrap();
        control.record(Some(sample(201)));
        assert!(matches!(
            control.select(Some(sample(201)), Some(sample(202))),
            Some(ControlImage::First(0))
        ));
        control.extracted.0.store(359, Ordering::Relaxed);
        assert!(matches!(
            control.select(Some(sample(202)), Some(sample(203))),
            Some(ControlImage::Second(0))
        ));
        control.extracted.0.store(360, Ordering::Relaxed);
        assert!(control.end_update(203));
        assert!(control.selected);
        assert_eq!(control.pairs_started, 1);
        assert_eq!(control.cutoff_extraction(), None);
    }
}
