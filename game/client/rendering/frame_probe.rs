//! Temporary phase visibility for the supervised native frame diagnostic.

use std::{
    fs::File,
    io::{self, BufWriter, Write},
    path::{Path, PathBuf},
    sync::{
        Arc, Mutex, MutexGuard, OnceLock, PoisonError,
        mpsc::{self, SyncSender},
    },
    time::Instant,
};

use bevy::{
    diagnostic::FrameCount,
    prelude::*,
    render::{
        Extract, ExtractSchedule, Render, RenderApp, RenderSystems,
        renderer::{RenderGraph, RenderGraphSystems, render_system},
        view::window::{create_surfaces, prepare_windows},
    },
};

use super::super::play::{FrameControlSample, FrameControlSampleSet, RunnerMarks, RunnerTiming};

const WINDOW: u32 = 384;
const RENDER_SPAN_MARKS: usize = 10;
const COLUMNS: &str = "stream\tbevy_frame\tpf1_frame\tapp_first_ns\tapp_last_ns\textract_ns\tbefore_windows_ns\tafter_windows_ns\tbefore_render_set_ns\tafter_render_set_ns";

#[derive(Clone, Copy)]
enum Clock {
    App {
        prior: Option<u64>,
        current: Option<u64>,
        runner: Option<RunnerNs>,
    },
    Render {
        send: Option<(u64, u64)>,
        spans: [Option<u64>; RENDER_SPAN_MARKS],
    },
}

#[derive(Clone, Copy)]
struct RunnerNs {
    ordinal: Option<u64>,
    redraw_ns: Option<u64>,
    primary: Option<bool>,
    entered_ns: Option<u64>,
    returned: Option<(u64, u64)>,
}

impl RunnerNs {
    fn from_marks(marks: RunnerMarks, origin: Instant) -> Self {
        let ns = |instant: Instant| {
            u64::try_from(instant.checked_duration_since(origin)?.as_nanos()).ok()
        };
        let redraw_ns = marks.redraw_entered.and_then(ns);
        let entered_ns = marks.update_entered.and_then(ns);
        Self {
            ordinal: entered_ns.and(marks.ordinal),
            redraw_ns,
            primary: redraw_ns.and(marks.redraw_primary),
            entered_ns,
            returned: marks.returned.and_then(|(ordinal, stamp)| Some((ordinal, ns(stamp)?))),
        }
    }
}

#[derive(Clone, Copy)]
struct Row {
    clock: Option<Clock>,
    bevy: u32,
    pf1: u64,
    marks: [Option<u64>; 7],
    preparation: [Option<u64>; 3],
    fixed: Option<FixedPhase>,
    fixed_visits: Option<u64>,
    confirmations: Option<(ConfirmationPhase, u64)>,
}

#[derive(Clone, Copy)]
struct FixedPhase {
    before_ns: u64,
    overstep_ns: u128,
    delta_ns: u128,
    real_delta_ns: u128,
    max_delta_ns: u128,
    timestep_ns: u128,
    effective_speed: f64,
    first_visit_ns: Option<u64>,
    after: Option<(u64, u128, u128)>,
}

impl FixedPhase {
    fn reconciles(self, visits: u64, admission_ns: u64) -> bool {
        let Some((after_ns, remainder_ns, after_timestep_ns)) = self.after else {
            return false;
        };
        let step = self.timestep_ns;
        if step == 0
            || self.overstep_ns >= step
            || remainder_ns >= step
            || after_timestep_ns != step
            || !self.effective_speed.is_finite()
            || self.effective_speed < 0.0
            || self.delta_ns > self.max_delta_ns
            || self.before_ns > after_ns
            || after_ns > admission_ns
        {
            return false;
        }
        match self.first_visit_ns {
            Some(stamp) if visits > 0 && (self.before_ns..=after_ns).contains(&stamp) => {}
            None if visits == 0 => {}
            _ => return false,
        }
        let consumed = step
            .checked_mul(u128::from(visits))
            .and_then(|spent| spent.checked_add(remainder_ns));
        consumed.is_some() && self.overstep_ns.checked_add(self.delta_ns) == consumed
    }
}

const STREAMS: [&str; 2] = ["app", "render"];

#[derive(Default)]
struct Stream {
    rows: Vec<Row>,
    closed: bool,
}

struct Shared {
    start: OnceLock<u32>,
    origin: Instant,
    directory: PathBuf,
    streams: Mutex<[Stream; 2]>,
    // Held across the file writes, so a second caller waits for them to finish.
    written: Mutex<bool>,
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Shared {
    fn new(directory: PathBuf) -> Self {
        Self {
            start: OnceLock::new(),
            origin: Instant::now(),
            directory,
            streams: Mutex::new(std::array::from_fn(|_| Stream {
                rows: Vec::with_capacity(WINDOW as usize),
                closed: false,
            })),
            written: Mutex::new(false),
        }
    }

    // Writes once, for whichever of the writer thread and exit guard asks first.
    fn seal(&self) {
        let mut written = lock(&self.written);
        let Some(&start) = self.start.get() else {
            return;
        };
        if std::mem::replace(&mut *written, true) {
            return;
        }
        let (complete, [app, render]) = {
            let mut streams = lock(&self.streams);
            (
                streams.iter().all(|stream| stream.closed),
                std::array::from_fn(|slot| Batch {
                    stream: STREAMS[slot],
                    rows: std::mem::take(&mut streams[slot].rows),
                    start,
                }),
            )
        };
        if let Err(error) = write_probe(&self.directory, &app, &render, complete) {
            eprintln!("client_frame_phase_probe_error {error}");
        }
    }
}

// The app drops this on an early exit and while unwinding from a panic.
#[derive(Resource)]
struct ExitGuard(Arc<Shared>);

impl Drop for ExitGuard {
    fn drop(&mut self) {
        self.0.seal();
    }
}

struct Batch {
    stream: &'static str,
    rows: Vec<Row>,
    start: u32,
}

struct Recorder {
    shared: Arc<Shared>,
    slot: usize,
    ready: SyncSender<()>,
    open: bool,
}

impl Recorder {
    fn stamp(&self) -> u64 {
        self.shared.origin.elapsed().as_nanos() as u64
    }

    fn push(&mut self, row: Row) {
        if self.open {
            let rows = &mut lock(&self.shared.streams)[self.slot].rows;
            if rows.len() < WINDOW as usize {
                rows.push(row);
            }
        }
    }

    fn amend_last(&mut self, amend: impl FnOnce(&mut Row)) {
        if self.open
            && let Some(row) = lock(&self.shared.streams)[self.slot].rows.last_mut()
        {
            amend(row);
        }
    }

    fn in_window(&self, frame: u32) -> bool {
        self.open
            && self.shared.start.get().is_some_and(|start| {
                frame
                    .checked_sub(*start)
                    .is_some_and(|offset| offset < WINDOW)
            })
    }

    fn finish_if_due(&mut self, frame: u32) {
        let Some(&start) = self.shared.start.get() else {
            return;
        };
        if self.open
            && frame
                .checked_sub(start)
                .is_some_and(|offset| offset >= WINDOW - 1)
        {
            self.open = false;
            lock(&self.shared.streams)[self.slot].closed = true;
            // One slot per producer. Never wait or perform file I/O from a schedule.
            let _ = self.ready.try_send(());
        }
    }
}

#[derive(Clone, Copy)]
pub(in crate::client) struct ConfirmationObservation {
    epoch: u64,
    tick: u64,
    body: u64,
    observed_ns: u64,
}

#[derive(Clone, Copy, Default)]
struct ConfirmationPhase {
    reader_ran: bool,
    first_seen: Option<ConfirmationObservation>,
    first_applied: Option<(ConfirmationObservation, bool, u64)>,
}

#[derive(Resource)]
pub(in crate::client) struct AppMarks {
    record: Recorder,
    first: Option<(u32, u64)>,
    fixed: Option<FixedPhase>,
    clock: Option<Clock>,
    confirmations: ConfirmationPhase,
}

impl ConfirmationPhase {
    fn observe(
        &mut self,
        key: (u64, u64, u64),
        stamp: impl FnOnce() -> u64,
    ) -> Option<ConfirmationObservation> {
        if !self.reader_ran || self.first_seen.is_some() {
            return None;
        }
        let (epoch, tick, body) = key;
        let seen = ConfirmationObservation {
            epoch,
            tick,
            body,
            observed_ns: stamp(),
        };
        self.first_seen = Some(seen);
        Some(seen)
    }

    fn admit(
        &self,
        key: (u64, u64, u64),
        first_read: Option<ConfirmationObservation>,
        stamp: impl FnOnce() -> u64,
    ) -> Option<(ConfirmationObservation, bool)> {
        if !self.reader_ran || self.first_applied.is_some() {
            return None;
        }
        Some(match first_read {
            Some(seen) => (seen, true),
            None => {
                let (epoch, tick, body) = key;
                (
                    ConfirmationObservation {
                        epoch,
                        tick,
                        body,
                        observed_ns: stamp(),
                    },
                    false,
                )
            }
        })
    }

    fn apply(
        &mut self,
        admitted: Option<(ConfirmationObservation, bool)>,
        stamp: impl FnOnce() -> u64,
    ) {
        if let Some((seen, at_read)) = admitted {
            self.first_applied = Some((seen, at_read, stamp()));
        }
    }
}

impl AppMarks {
    pub(in crate::client) fn confirmation_reader_ran(&mut self) {
        if self.record.open && self.first.is_some() {
            self.confirmations.reader_ran = true;
        }
    }

    pub(in crate::client) fn confirmation_observed(
        &mut self,
        epoch: u64,
        tick: u64,
        body: u64,
    ) -> Option<ConfirmationObservation> {
        self.confirmations
            .observe((epoch, tick, body), || self.record.stamp())
    }

    pub(in crate::client) fn confirmation_admitted(
        &self,
        epoch: u64,
        tick: u64,
        body: u64,
        first_read: Option<ConfirmationObservation>,
    ) -> Option<(ConfirmationObservation, bool)> {
        self.confirmations
            .admit((epoch, tick, body), first_read, || self.record.stamp())
    }

    pub(in crate::client) fn confirmation_applied(
        &mut self,
        admitted: Option<(ConfirmationObservation, bool)>,
    ) {
        self.confirmations.apply(admitted, || self.record.stamp());
    }
}

#[derive(Resource)]
struct RenderMarks {
    record: Recorder,
    pending: Option<Row>,
}

pub(super) fn install(app: &mut App, directory: PathBuf) {
    let Some(render) = app.get_sub_app_mut(RenderApp) else {
        return;
    };
    let shared = Arc::new(Shared::new(directory));
    let (ready, full) = mpsc::sync_channel::<()>(2);
    let writer = shared.clone();
    if let Err(error) = std::thread::Builder::new()
        .name("wreckshop-frame-phases".into())
        .spawn(move || {
            if full.recv().is_ok() && full.recv().is_ok() {
                writer.seal();
            }
        })
    {
        eprintln!("client_frame_phase_probe_error {error}");
        return;
    }
    let recorder = |slot| Recorder {
        shared: shared.clone(),
        slot,
        ready: ready.clone(),
        open: true,
    };
    render
        .init_resource::<bevy::render::RenderTimeObservation>()
        .insert_resource(RenderMarks {
            record: recorder(1),
            pending: None,
        })
        .add_systems(ExtractSchedule, extract)
        .add_systems(
            Render,
            (
                before_windows
                    .in_set(RenderSystems::PrepareViews)
                    .after(create_surfaces)
                    .before(prepare_windows),
                after_windows
                    .in_set(RenderSystems::PrepareViews)
                    .after(prepare_windows),
                after_prepare_views
                    .after(RenderSystems::PrepareViews)
                    .before(RenderSystems::Queue),
                after_queue
                    .after(RenderSystems::Queue)
                    .before(RenderSystems::PhaseSort),
                after_phase_sort
                    .after(RenderSystems::PhaseSort)
                    .before(RenderSystems::Prepare),
                before_resources
                    .in_set(RenderSystems::Prepare)
                    .before_ignore_deferred(RenderSystems::PrepareResources),
                after_resources
                    .in_set(RenderSystems::Prepare)
                    .after_ignore_deferred(RenderSystems::PrepareResources)
                    .before_ignore_deferred(RenderSystems::PrepareResourcesBatchPhases),
                before_bind_groups
                    .in_set(RenderSystems::Prepare)
                    .after_ignore_deferred(RenderSystems::PrepareResourcesFlush)
                    .before_ignore_deferred(RenderSystems::PrepareBindGroups),
                after_bind_groups
                    .in_set(RenderSystems::Prepare)
                    .after_ignore_deferred(RenderSystems::PrepareBindGroups),
                before_render_set
                    .after(RenderSystems::Prepare)
                    .before(RenderSystems::Render),
                before_renderer
                    .in_set(RenderSystems::Render)
                    .before_ignore_deferred(render_system),
                after_renderer
                    .in_set(RenderSystems::Render)
                    .after_ignore_deferred(render_system),
                after_render_set
                    .after(RenderSystems::Render)
                    .before(RenderSystems::Cleanup),
            ),
        )
        .add_systems(
            RenderGraph,
            (
                before_graph
                    .before_ignore_deferred(RenderGraphSystems::Begin)
                    .before_ignore_deferred(RenderGraphSystems::Render)
                    .before_ignore_deferred(RenderGraphSystems::Submit)
                    .before_ignore_deferred(RenderGraphSystems::Finish),
                before_graph_submit
                    .after_ignore_deferred(before_graph)
                    .after_ignore_deferred(RenderGraphSystems::Begin)
                    .after_ignore_deferred(RenderGraphSystems::Render)
                    .before_ignore_deferred(RenderGraphSystems::Submit)
                    .before_ignore_deferred(RenderGraphSystems::Finish),
                after_graph_submit
                    .after_ignore_deferred(before_graph_submit)
                    .after_ignore_deferred(RenderGraphSystems::Submit)
                    .before_ignore_deferred(RenderGraphSystems::Finish),
                after_graph
                    .after_ignore_deferred(after_graph_submit)
                    .after_ignore_deferred(RenderGraphSystems::Finish),
            ),
        );
    app.insert_resource(ExitGuard(shared.clone()));
    app.insert_resource(AppMarks {
        record: recorder(0),
        first: None,
        fixed: None,
        clock: None,
        confirmations: ConfirmationPhase::default(),
    })
    .add_systems(First, app_first)
    .add_systems(
        RunFixedMainLoop,
        (
            before_fixed
                .after(RunFixedMainLoopSystems::BeforeFixedMainLoop)
                .before(RunFixedMainLoopSystems::FixedMainLoop),
            after_fixed
                .after(RunFixedMainLoopSystems::FixedMainLoop)
                .before(RunFixedMainLoopSystems::AfterFixedMainLoop),
        ),
    )
    .add_systems(FixedFirst, first_fixed_visit)
    .add_systems(Last, app_last.after(FrameControlSampleSet));
}

fn app_first(frame: Res<FrameCount>, mut marks: ResMut<AppMarks>) {
    marks.clock = None;
    marks.fixed = None;
    marks.confirmations = ConfirmationPhase::default();
    if marks.record.open {
        marks.first = frame
            .0
            .checked_add(1)
            .map(|next| (next, marks.record.stamp()));
    }
}

fn before_fixed(
    fixed: Res<Time<Fixed>>,
    virtual_time: Res<Time<Virtual>>,
    real_time: Res<Time<Real>>,
    strategy: Res<bevy::time::TimeUpdateStrategy>,
    mut previous: Local<Option<u64>>,
    mut marks: ResMut<AppMarks>,
) {
    if marks.first.is_some() && marks.record.open {
        marks.fixed = Some(FixedPhase {
            before_ns: marks.record.stamp(),
            overstep_ns: fixed.overstep().as_nanos(),
            delta_ns: virtual_time.delta().as_nanos(),
            real_delta_ns: real_time.delta().as_nanos(),
            max_delta_ns: virtual_time.max_delta().as_nanos(),
            timestep_ns: fixed.timestep().as_nanos(),
            effective_speed: virtual_time.effective_speed_f64(),
            first_visit_ns: None,
            after: None,
        });
        let current = real_time
            .last_update()
            .filter(|_| matches!(*strategy, bevy::time::TimeUpdateStrategy::Automatic))
            .and_then(|instant| instant.checked_duration_since(marks.record.shared.origin))
            .and_then(|elapsed| u64::try_from(elapsed.as_nanos()).ok());
        marks.clock = current.map(|current| Clock::App {
            prior: *previous,
            current: Some(current),
            runner: None,
        });
        *previous = current;
    }
}

fn first_fixed_visit(mut marks: ResMut<AppMarks>) {
    if let Some(mut phase) = marks.fixed
        && phase.first_visit_ns.is_none()
    {
        phase.first_visit_ns = Some(marks.record.stamp());
        marks.fixed = Some(phase);
    }
}

fn after_fixed(fixed: Res<Time<Fixed>>, mut marks: ResMut<AppMarks>) {
    if let Some(mut phase) = marks.fixed {
        phase.after = Some((
            marks.record.stamp(),
            fixed.overstep().as_nanos(),
            fixed.timestep().as_nanos(),
        ));
        marks.fixed = Some(phase);
    }
}

fn valid_sample(sample: &FrameControlSample, frame: u32) -> bool {
    sample.bevy_frame == frame && sample.confirmed.is_some() && sample.epoch.is_some()
}

fn app_last(
    frame: Res<FrameCount>,
    sample: Option<Res<FrameControlSample>>,
    runner: Option<Res<RunnerTiming>>,
    mut marks: ResMut<AppMarks>,
) {
    if let Some(sample) = sample.filter(|sample| valid_sample(sample, frame.0)) {
        marks.record.shared.start.get_or_init(|| frame.0);
        if marks.record.in_window(frame.0)
            && let Some((_, first)) = marks.first.filter(|(number, _)| *number == frame.0)
        {
            let end = marks.record.stamp();
            let fixed = marks
                .fixed
                .filter(|phase| phase.reconciles(sample.fixed_visits, end));
            let confirmations = Some((marks.confirmations, sample.applied_samples));
            let origin = marks.record.shared.origin;
            let runner = runner
                .and_then(|timing| timing.for_frame(frame.0, sample.pf1_frame))
                .map(|timing| RunnerNs::from_marks(timing, origin));
            let (prior, current) = match marks.clock {
                Some(Clock::App { prior, current, .. }) => (prior, current),
                _ => (None, None),
            };
            let clock = Some(Clock::App { prior, current, runner });
            marks.record.push(Row {
                clock,
                bevy: frame.0,
                pf1: sample.pf1_frame,
                marks: [Some(first), Some(end), None, None, None, None, None],
                preparation: [None; 3],
                fixed,
                fixed_visits: Some(sample.fixed_visits),
                confirmations,
            });
        }
    }
    marks.record.finish_if_due(frame.0);
}

fn extract(
    frame: Extract<Res<FrameCount>>,
    sample: Extract<Option<Res<FrameControlSample>>>,
    observation: Res<bevy::render::RenderTimeObservation>,
    mut previous: Local<Option<(u32, u64)>>,
    mut marks: ResMut<RenderMarks>,
) {
    // The previous update has completed send_time before this extract. Do not
    // bind a skipped render, stale observation or missing row to another frame.
    let last = observation.last_send();
    let origin = marks.record.shared.origin;
    if let Some((key, expected)) = *previous
        && let Some((ordinal, instant)) = last
        && ordinal == expected
        && let Some(elapsed) = instant.checked_duration_since(origin)
        && let Ok(sent) = u64::try_from(elapsed.as_nanos())
    {
        marks.record.amend_last(|row| {
            if row.bevy == key
                && let Some(Clock::Render { send, .. }) = &mut row.clock
            {
                *send = Some((ordinal, sent));
            }
        });
    }
    *previous = marks
        .record
        .in_window(frame.0)
        .then(|| (frame.0, last.map_or(1, |(ordinal, _)| ordinal + 1)));
    // An extract without its later render brackets remains missing from the batch.
    marks.pending = sample
        .as_ref()
        .filter(|sample| valid_sample(sample, frame.0) && marks.record.in_window(frame.0))
        .map(|sample| Row {
            clock: Some(Clock::Render {
                send: None,
                spans: [None; RENDER_SPAN_MARKS],
            }),
            bevy: frame.0,
            pf1: sample.pf1_frame,
            marks: [
                None,
                None,
                Some(marks.record.stamp()),
                None,
                None,
                None,
                None,
            ],
            preparation: [None; 3],
            fixed: None,
            fixed_visits: None,
            confirmations: None,
        });
    // A missing final sample still closes the bounded expectation.
    if marks.pending.is_none() {
        marks.record.finish_if_due(frame.0);
    }
}

impl RenderMarks {
    fn mark(&mut self, column: usize) {
        if let Some(row) = &mut self.pending {
            row.marks[column] = Some(self.record.stamp());
        }
    }

    fn mark_preparation(&mut self, column: usize) {
        if let Some(row) = &mut self.pending {
            row.preparation[column] = Some(self.record.stamp());
        }
    }

    fn mark_render_span(&mut self, column: usize) {
        if let Some(row) = &mut self.pending
            && let Some(Clock::Render { spans, .. }) = &mut row.clock
        {
            spans[column] = Some(self.record.stamp());
        }
    }
}

fn before_windows(mut marks: ResMut<RenderMarks>) {
    marks.mark(3);
}
fn after_windows(mut marks: ResMut<RenderMarks>) {
    marks.mark(4);
}

fn after_prepare_views(mut marks: ResMut<RenderMarks>) {
    marks.mark_preparation(0);
}

fn after_queue(mut marks: ResMut<RenderMarks>) {
    marks.mark_preparation(1);
}

fn after_phase_sort(mut marks: ResMut<RenderMarks>) {
    marks.mark_preparation(2);
}
fn before_resources(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(0);
}

fn after_resources(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(1);
}

fn before_bind_groups(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(2);
}

fn after_bind_groups(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(3);
}

fn before_render_set(mut marks: ResMut<RenderMarks>) {
    marks.mark(5);
}

fn before_renderer(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(4);
}

fn after_renderer(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(5);
}

fn before_graph(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(6);
}

fn after_graph(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(7);
}

// Submit includes uncovered swap chains as well as pending command buffers.
fn before_graph_submit(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(8);
}

fn after_graph_submit(mut marks: ResMut<RenderMarks>) {
    marks.mark_render_span(9);
}

fn after_render_set(mut marks: ResMut<RenderMarks>) {
    marks.mark(6);
    if let Some(row) = marks.pending.take() {
        marks.record.push(row);
        marks.record.finish_if_due(row.bevy);
    }
}

type TableWriter<'a> = &'a dyn Fn(&mut BufWriter<File>) -> io::Result<()>;

// An incomplete window gets its own file names and a first line that no
// full-window header matches. One failed table does not stop the others.
fn write_probe(directory: &Path, app: &Batch, render: &Batch, complete: bool) -> io::Result<()> {
    let tables: [(&str, TableWriter); 7] = [
        ("frame-phases", &|out| write_batches(out, [app, render])),
        ("frame-prepare", &|out| write_prepare(out, render)),
        ("frame-fixed-phase", &|out| write_fixed(out, app)),
        ("frame-confirmation", &|out| write_confirmations(out, app)),
        ("frame-clock", &|out| write_clock(out, app, render)),
        ("frame-render-spans", &|out| write_render_spans(out, render)),
        ("frame-runner", &|out| write_runner(out, app, render)),
    ];
    let suffix = if complete { "tsv" } else { "incomplete.tsv" };
    let mut failed = Vec::new();
    for (name, write) in tables {
        let result = (|| {
            let path = directory.join(format!("{name}.{suffix}"));
            let mut out = BufWriter::new(File::create_new(path)?);
            if !complete {
                writeln!(
                    out,
                    "# incomplete\twindow={WINDOW}\tapp_rows={}\trender_rows={}",
                    app.rows.len(),
                    render.rows.len()
                )?;
            }
            write(&mut out)?;
            out.flush()
        })();
        if let Err(error) = result {
            failed.push(format!("{name}: {error}"));
        }
    }
    if failed.is_empty() {
        Ok(())
    } else {
        Err(io::Error::other(failed.join("; ")))
    }
}

fn write_runner(mut out: impl Write, app: &Batch, render: &Batch) -> io::Result<()> {
    writeln!(out, "# frame-runner-v1\twindow={WINDOW}\tanchor={}", app.start)?;
    writeln!(
        out,
        concat!(
            "bevy_frame\tpf1_frame\tupdate_ordinal\tredraw_primary\tredraw_enter_ns\tupdate_enter_ns",
            "\tprior_return_ordinal\tprior_return_ns\tthis_return_ns\tapp_last_ns\tmatching_extract_tap_ns",
            "\tprimary_redraw_to_update_ns\tprior_return_to_update_ns\tapp_last_to_return_ns",
            "\tapp_last_to_matching_extract_tap_ns"
        )
    )?;
    let runner = |row: &Row| match row.clock {
        Some(Clock::App { runner, .. }) => runner,
        _ => None,
    };
    let span = |start: Option<u64>, end: Option<u64>| end?.checked_sub(start?);
    for (index, row) in app.rows.iter().enumerate() {
        let current = runner(row);
        let ordinal = current.and_then(|sample| sample.ordinal);
        let redraw = current.and_then(|sample| sample.redraw_ns);
        let primary = current.and_then(|sample| sample.primary);
        let entered = current.and_then(|sample| sample.entered_ns);
        let prior = current.and_then(|sample| sample.returned);
        let this_return = app
            .rows
            .get(index + 1)
            .and_then(runner)
            .and_then(|sample| sample.returned)
            .filter(|(returned, _)| Some(*returned) == ordinal)
            .map(|(_, stamp)| stamp);
        let last = row.marks[1];
        let extract = render
            .rows
            .iter()
            .find(|render| render.bevy == row.bevy && render.pf1 == row.pf1)
            .and_then(|render| render.marks[2]);
        write!(out, "{}\t{}\t", row.bevy, row.pf1)?;
        if let Some(ordinal) = ordinal {
            write!(out, "{ordinal}")?;
        }
        write!(out, "\t")?;
        if let Some(primary) = primary {
            write!(out, "{primary}")?;
        }
        for value in [
            redraw,
            entered,
            prior.map(|(ordinal, _)| ordinal),
            prior.map(|(_, stamp)| stamp),
            this_return,
            last,
            extract,
            span(redraw.filter(|_| primary == Some(true)), entered),
            span(prior.map(|(_, stamp)| stamp), entered),
            span(last, this_return),
            span(last, extract),
        ] {
            write!(out, "\t")?;
            if let Some(value) = value {
                write!(out, "{value}")?;
            }
        }
        writeln!(out)?;
    }
    writeln!(
        out,
        "# end\tapp={}\trender={}",
        app.rows.len(),
        render.rows.len()
    )
}

fn write_render_spans(mut out: impl Write, render: &Batch) -> io::Result<()> {
    writeln!(
        out,
        "# frame-render-spans-v1\twindow={WINDOW}\tanchor={}",
        render.start
    )?;
    writeln!(
        out,
        concat!(
            "bevy_frame\tpf1_frame\tsend_ordinal",
            "\tbefore_resources_ns\tafter_resources_ns",
            "\tbefore_bind_groups_ns\tafter_bind_groups_ns",
            "\tbefore_renderer_ns\tafter_renderer_ns",
            "\tbefore_graph_ns\tafter_graph_ns",
            "\tbefore_graph_submit_ns\tafter_graph_submit_ns"
        )
    )?;
    for row in &render.rows {
        let (send, spans) = match row.clock {
            Some(Clock::Render { send, spans }) => (send, spans),
            _ => (None, [None; RENDER_SPAN_MARKS]),
        };
        write!(out, "{}\t{}\t", row.bevy, row.pf1)?;
        if let Some((ordinal, _)) = send {
            write!(out, "{ordinal}")?;
        }
        for stamp in spans {
            write!(out, "\t")?;
            if let Some(stamp) = stamp {
                write!(out, "{stamp}")?;
            }
        }
        writeln!(out)?;
    }
    writeln!(
        out,
        "# end\trender\trecorded={}\tanchor={}",
        render.rows.len(),
        render.start
    )
}

// Classify automatic clock samples only inside complete send coverage. The
// last render has no following extract and cannot supply this window's app.
fn write_clock(mut out: impl Write, app: &Batch, render: &Batch) -> io::Result<()> {
    writeln!(out, "# frame-clock-v1\twindow={WINDOW}\tanchor={}", app.start)?;
    writeln!(
        out,
        "stream\tbevy_frame\tpf1_frame\tinstant_ns\trelation\tsend_ordinal"
    )?;
    let mut sends = Vec::new();
    for row in &render.rows {
        write!(out, "render\t{}\t{}\t", row.bevy, row.pf1)?;
        if let Some(Clock::Render {
            send: Some((ordinal, sent)),
            ..
        }) = row.clock
        {
            sends.push((ordinal, sent));
            writeln!(out, "{sent}\tsent\t{ordinal}")?;
        } else {
            writeln!(out, "\tunresolved\t")?;
        }
    }
    let ordered = sends.windows(2).all(|w| w[0].1 <= w[1].1 && w[0].0 < w[1].0);
    for row in &app.rows {
        let (prior, current) = match row.clock {
            Some(Clock::App { prior, current, .. }) => (prior, current),
            _ => (None, None),
        };
        for (key, sample) in [("prior", prior), ("current", current)] {
            write!(out, "{key}\t{}\t{}\t", row.bevy, row.pf1)?;
            if let Some(ns) = sample {
                write!(out, "{ns}")?;
                let i = sends.partition_point(|&(_, sent)| sent < ns);
                if ordered && i > 0 && i < sends.len() && sends[i - 1].0 + 1 == sends[i].0 {
                    let (ordinal, sent) = sends[i];
                    if ns < sent {
                        writeln!(out, "\tfallback\t")?;
                        continue;
                    }
                    // A timestamp match is not a receiver branch observation.
                    if sends
                        .get(i + 1)
                        .is_some_and(|&(next, later)| next == ordinal + 1 && later > ns)
                    {
                        writeln!(out, "\tmatch\t{ordinal}")?;
                        continue;
                    }
                }
            }
            writeln!(out, "\tunresolved\t")?;
        }
    }
    writeln!(
        out,
        "# end\tapp={}\trender={}",
        app.rows.len(),
        render.rows.len()
    )
}

fn write_confirmations(mut out: impl Write, app: &Batch) -> io::Result<()> {
    writeln!(
        out,
        "# frame-confirmation-v1\twindow={WINDOW}\tanchor={}",
        app.start
    )?;
    writeln!(
        out,
        "bevy_frame\tpf1_frame\tcoverage\tapplied_count\tfirst_epoch\tfirst_tick\tfirst_body\tfirst_seen_ns\tapplied_epoch\tapplied_tick\tapplied_body\tapplied_pre_ns\tapplied_pre_boundary\tapplied_ns"
    )?;
    for row in &app.rows {
        write!(out, "{}\t{}", row.bevy, row.pf1)?;
        if let Some((phase, count)) = row.confirmations
            && phase.reader_ran
            && (count != 0) == phase.first_applied.is_some()
        {
            write!(out, "\tobserved\t{count}")?;
            write_confirmation_observation(&mut out, phase.first_seen)?;
            let applied = phase.first_applied;
            write_confirmation_observation(&mut out, applied.map(|(seen, _, _)| seen))?;
            if let Some((_, at_read, stamp)) = applied {
                writeln!(
                    out,
                    "\t{}\t{stamp}",
                    if at_read { "read" } else { "admission" }
                )?;
            } else {
                writeln!(out, "\t\t")?;
            }
        } else {
            writeln!(out, "\tmissing\t\t\t\t\t\t\t\t\t\t\t")?;
        }
    }
    writeln!(
        out,
        "# end\tapp\trecorded={}\tanchor={}",
        app.rows.len(),
        app.start
    )
}

fn write_confirmation_observation(
    mut out: impl Write,
    seen: Option<ConfirmationObservation>,
) -> io::Result<()> {
    if let Some(seen) = seen {
        write!(
            out,
            "\t{}\t{}\t{}\t{}",
            seen.epoch, seen.tick, seen.body, seen.observed_ns
        )
    } else {
        write!(out, "\t\t\t\t")
    }
}

fn write_batches(mut out: impl Write, batches: [&Batch; 2]) -> io::Result<()> {
    writeln!(
        out,
        "# frame-phase-v1\twindow={WINDOW}\tanchor={}",
        batches[0].start
    )?;
    writeln!(out, "{COLUMNS}")?;
    for batch in batches {
        for row in &batch.rows {
            write!(out, "{}\t{}\t{}", batch.stream, row.bevy, row.pf1)?;
            for stamp in row.marks {
                if let Some(stamp) = stamp {
                    write!(out, "\t{stamp}")?;
                } else {
                    write!(out, "\t")?;
                }
            }
            writeln!(out)?;
        }
        writeln!(
            out,
            "# end\t{}\trecorded={}\tanchor={}",
            batch.stream,
            batch.rows.len(),
            batch.start
        )?;
    }
    Ok(())
}

fn write_prepare(mut out: impl Write, render: &Batch) -> io::Result<()> {
    writeln!(
        out,
        "# frame-prepare-v1\twindow={WINDOW}\tanchor={}",
        render.start
    )?;
    writeln!(
        out,
        "bevy_frame\tpf1_frame\tafter_prepare_views_ns\tafter_queue_ns\tafter_phase_sort_ns"
    )?;
    for row in &render.rows {
        write!(out, "{}\t{}", row.bevy, row.pf1)?;
        for stamp in row.preparation {
            if let Some(stamp) = stamp {
                write!(out, "\t{stamp}")?;
            } else {
                write!(out, "\t")?;
            }
        }
        writeln!(out)?;
    }
    writeln!(
        out,
        "# end\trender\trecorded={}\tanchor={}",
        render.rows.len(),
        render.start
    )
}

fn write_fixed(mut out: impl Write, app: &Batch) -> io::Result<()> {
    writeln!(
        out,
        "# frame-fixed-phase-v1\twindow={WINDOW}\tanchor={}",
        app.start
    )?;
    writeln!(
        out,
        "bevy_frame\tpf1_frame\tadmission_ns\tfixed_visits\tbefore_ns\toverstep_ns\tvirtual_delta_ns\treal_delta_ns\tmax_delta_ns\ttimestep_ns\teffective_speed\tfirst_visit_ns\tafter_ns\tremainder_ns"
    )?;
    for row in &app.rows {
        write!(
            out,
            "{}\t{}\t{}\t{}",
            row.bevy,
            row.pf1,
            row.marks[1].expect("app admission mark"),
            row.fixed_visits.expect("app fixed visit count")
        )?;
        if let Some(phase) = row.fixed
            && let Some((after_ns, remainder_ns, _)) = phase.after
        {
            write!(
                out,
                "\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t",
                phase.before_ns,
                phase.overstep_ns,
                phase.delta_ns,
                phase.real_delta_ns,
                phase.max_delta_ns,
                phase.timestep_ns,
                phase.effective_speed,
            )?;
            if let Some(first) = phase.first_visit_ns {
                write!(out, "{first}")?;
            }
            writeln!(out, "\t{after_ns}\t{remainder_ns}")?;
        } else {
            writeln!(out, "\t\t\t\t\t\t\t\t\t\t")?;
        }
    }
    writeln!(
        out,
        "# end\tapp\trecorded={}\tanchor={}",
        app.rows.len(),
        app.start
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    include!("cases/frame_probe/fixed_phase_reconciles_observed_admission.rs");

    include!("cases/frame_probe/preparation_ledger_preserves_keys_and_missing_boundary.rs");

    include!("cases/frame_probe/confirmation_ledger_distinguishes_zero_applied_and_missing.rs");

    include!("cases/frame_probe/early_exit_keeps_partial_rows_marked_incomplete.rs");

    include!("cases/frame_probe/reached_window_keeps_full_table_names.rs");
}
