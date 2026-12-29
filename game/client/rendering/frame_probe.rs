//! Temporary phase visibility for the supervised native frame diagnostic.

use std::{
    fs::File,
    io::{self, BufWriter, Write},
    path::PathBuf,
    sync::{
        Arc, OnceLock,
        mpsc::{self, SyncSender},
    },
    time::Instant,
};

use bevy::{
    diagnostic::FrameCount,
    prelude::*,
    render::{
        Extract, ExtractSchedule, Render, RenderApp, RenderSystems,
        view::window::{create_surfaces, prepare_windows},
    },
};

use super::super::play::{FrameControlSample, FrameControlSampleSet};

const WINDOW: u32 = 384;
const COLUMNS: &str = "stream\tbevy_frame\tpf1_frame\tapp_first_ns\tapp_last_ns\textract_ns\tbefore_windows_ns\tafter_windows_ns\tbefore_render_set_ns\tafter_render_set_ns";

#[derive(Clone, Copy)]
enum Clock {
    App { prior: Option<u64>, current: u64 },
    Render { ordinal: u64, sent: u64 },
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

struct Shared {
    start: OnceLock<u32>,
    origin: Instant,
}

struct Batch {
    stream: &'static str,
    rows: Vec<Row>,
    start: u32,
}

struct Recorder {
    shared: Arc<Shared>,
    rows: Vec<Row>,
    tx: Option<SyncSender<Batch>>,
    stream: &'static str,
}

impl Recorder {
    fn stamp(&self) -> u64 {
        self.shared.origin.elapsed().as_nanos() as u64
    }

    fn push(&mut self, row: Row) {
        if self.tx.is_some() && self.rows.len() < WINDOW as usize {
            self.rows.push(row);
        }
    }

    fn in_window(&self, frame: u32) -> bool {
        self.tx.is_some()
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
        if frame
            .checked_sub(start)
            .is_some_and(|offset| offset >= WINDOW - 1)
            && let Some(tx) = self.tx.take()
        {
            // One slot per producer. Never wait or perform file I/O from a schedule.
            let _ = tx.try_send(Batch {
                stream: self.stream,
                rows: std::mem::take(&mut self.rows),
                start,
            });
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
        if self.record.tx.is_some() && self.first.is_some() {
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
    let path = directory.join("frame-phases.tsv");
    let (tx, rx) = mpsc::sync_channel::<Batch>(2);
    if let Err(error) = std::thread::Builder::new()
        .name("wreckshop-frame-phases".into())
        .spawn(move || {
            if let (Ok(first), Ok(second)) = (rx.recv(), rx.recv())
                && let Err(error) = write_probe(path, first, second)
            {
                eprintln!("client_frame_phase_probe_error {error}");
            }
        })
    {
        eprintln!("client_frame_phase_probe_error {error}");
        return;
    }
    let shared = Arc::new(Shared {
        start: OnceLock::new(),
        origin: Instant::now(),
    });
    let recorder = |stream| Recorder {
        shared: shared.clone(),
        rows: Vec::with_capacity(WINDOW as usize),
        tx: Some(tx.clone()),
        stream,
    };
    render
        .init_resource::<bevy::render::RenderTimeObservation>()
        .insert_resource(RenderMarks {
            record: recorder("render"),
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
                before_render_set
                    .after(RenderSystems::Prepare)
                    .before(RenderSystems::Render),
                after_render_set
                    .after(RenderSystems::Render)
                    .before(RenderSystems::Cleanup),
            ),
        );
    app.insert_resource(AppMarks {
        record: recorder("app"),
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
    if marks.record.tx.is_some() {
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
    if marks.first.is_some() && marks.record.tx.is_some() {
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
            current,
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
            let clock = marks.clock;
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
        && let Some(row) = marks.record.rows.last_mut()
        && row.bevy == key
        && let Some(elapsed) = instant.checked_duration_since(origin)
        && let Ok(sent) = u64::try_from(elapsed.as_nanos())
    {
        row.clock = Some(Clock::Render { ordinal, sent });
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
            clock: None,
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
fn before_render_set(mut marks: ResMut<RenderMarks>) {
    marks.mark(5);
}

fn after_render_set(mut marks: ResMut<RenderMarks>) {
    marks.mark(6);
    if let Some(row) = marks.pending.take() {
        marks.record.push(row);
        marks.record.finish_if_due(row.bevy);
    }
}

fn write_probe(path: PathBuf, first: Batch, second: Batch) -> io::Result<()> {
    write_batches(&path, [&first, &second])?;
    let render = if first.stream == "render" {
        &first
    } else {
        &second
    };
    let mut out = BufWriter::new(File::create_new(path.with_file_name("frame-prepare.tsv"))?);
    write_prepare(&mut out, render)?;
    out.flush()?;
    let app = if first.stream == "app" {
        &first
    } else {
        &second
    };
    let mut out = BufWriter::new(File::create_new(
        path.with_file_name("frame-fixed-phase.tsv"),
    )?);
    write_fixed(&mut out, app)?;
    out.flush()?;
    let mut out = BufWriter::new(File::create_new(
        path.with_file_name("frame-confirmation.tsv"),
    )?);
    write_confirmations(&mut out, app)?;
    out.flush()?;
    let mut out = BufWriter::new(File::create_new(path.with_file_name("frame-clock.tsv"))?);
    write_clock(&mut out, app, render)?;
    out.flush()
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
        if let Some(Clock::Render { ordinal, sent }) = row.clock {
            sends.push((ordinal, sent));
            writeln!(out, "{sent}\tsent\t{ordinal}")?;
        } else {
            writeln!(out, "\tunresolved\t")?;
        }
    }
    let ordered = sends.windows(2).all(|w| w[0].1 <= w[1].1 && w[0].0 < w[1].0);
    for row in &app.rows {
        let (prior, current) = match row.clock {
            Some(Clock::App { prior, current }) => (prior, Some(current)),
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

fn write_batches(path: &std::path::Path, batches: [&Batch; 2]) -> io::Result<()> {
    let mut out = BufWriter::new(File::create_new(path)?);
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
    out.flush()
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

    #[test]
    fn fixed_phase_reconciles_observed_admission() {
        let zero = FixedPhase {
            before_ns: 20,
            overstep_ns: 4,
            delta_ns: 5,
            real_delta_ns: 5,
            max_delta_ns: 100,
            timestep_ns: 10,
            effective_speed: 1.0,
            first_visit_ns: None,
            after: Some((22, 9, 10)),
        };
        assert!(zero.reconciles(0, 23));
        assert!(!zero.reconciles(1, 23));
        let one = FixedPhase {
            overstep_ns: 9,
            delta_ns: 1,
            real_delta_ns: 1,
            first_visit_ns: Some(21),
            after: Some((22, 0, 10)),
            ..zero
        };
        assert!(one.reconciles(1, 23));
        let batch = Batch {
            stream: "app",
            start: 204,
            rows: vec![
                Row {
                    clock: None,
                    bevy: 204,
                    pf1: 301,
                    marks: [Some(18), Some(23), None, None, None, None, None],
                    preparation: [None; 3],
                    fixed: Some(one),
                    fixed_visits: Some(1),
                    confirmations: None,
                },
                Row {
                    clock: None,
                    bevy: 205,
                    pf1: 302,
                    marks: [Some(24), Some(30), None, None, None, None, None],
                    preparation: [None; 3],
                    fixed: None,
                    fixed_visits: Some(0),
                    confirmations: None,
                },
            ],
        };
        let mut bytes = Vec::new();
        write_fixed(&mut bytes, &batch).unwrap();
        let text = String::from_utf8(bytes).unwrap();
        let mut lines = text.lines().skip(2);
        assert_eq!(
            lines.next(),
            Some("204\t301\t23\t1\t20\t9\t1\t1\t100\t10\t1\t21\t22\t0")
        );
        assert_eq!(lines.next(), Some("205\t302\t30\t0\t\t\t\t\t\t\t\t\t\t"));
        assert!(!one.reconciles(0, 23));
        assert!(!one.reconciles(1, 21));
        assert!(
            !FixedPhase {
                after: Some((22, 1, 10)),
                ..one
            }
            .reconciles(1, 23)
        );
        assert!(
            !FixedPhase {
                after: Some((22, 0, 11)),
                ..one
            }
            .reconciles(1, 23)
        );
        assert!(!FixedPhase { after: None, ..one }.reconciles(1, 23));
    }

    #[test]
    fn preparation_ledger_preserves_keys_and_missing_boundary() {
        let batch = Batch {
            stream: "render",
            start: 204,
            rows: vec![Row {
                clock: None,
                bevy: 204,
                pf1: 301,
                marks: [None; 7],
                preparation: [Some(21), None, Some(35)],
                fixed: None,
                fixed_visits: None,
                confirmations: None,
            }],
        };
        let mut bytes = Vec::new();
        write_prepare(&mut bytes, &batch).unwrap();
        assert_eq!(
            String::from_utf8(bytes).unwrap(),
            concat!(
                "# frame-prepare-v1\twindow=384\tanchor=204\n",
                "bevy_frame\tpf1_frame\tafter_prepare_views_ns\tafter_queue_ns\tafter_phase_sort_ns\n",
                "204\t301\t21\t\t35\n",
                "# end\trender\trecorded=1\tanchor=204\n",
            )
        );
    }

    #[test]
    fn confirmation_ledger_distinguishes_zero_applied_and_missing() {
        // Timestamp requests use the same lazy helpers as the ordinary reader.
        let reads = std::cell::Cell::new(0_u64);
        let stamp = || {
            reads.set(reads.get() + 1);
            reads.get()
        };
        let mut phase = ConfirmationPhase {
            reader_ran: true,
            ..default()
        };
        for tick in 0..10_000 {
            phase.observe((3, tick, 9), stamp);
        }
        assert_eq!(reads.get(), 1);
        assert_eq!(phase.first_seen.unwrap().tick, 0);
        assert!(phase.first_applied.is_none());
        let admitted = phase.admit((3, 10_000, 9), None, stamp);
        phase.apply(admitted, stamp);
        let (event, at_read, after) = phase.first_applied.unwrap();
        assert_eq!(
            (event.tick, event.observed_ns, at_read, after),
            (10_000, 2, false, 3)
        );
        let subsequent = phase.admit((3, 10_001, 9), None, stamp);
        phase.apply(subsequent, stamp);
        assert_eq!(reads.get(), 3);

        reads.set(0);
        let mut phase = ConfirmationPhase {
            reader_ran: true,
            ..default()
        };
        let first = phase.observe((3, 1, 9), stamp);
        let admitted = phase.admit((3, 1, 9), first, stamp);
        phase.apply(admitted, stamp);
        assert_eq!(reads.get(), 2);
        assert!(phase.first_applied.unwrap().1);

        let seen = ConfirmationObservation {
            epoch: 3,
            tick: 42,
            body: 9,
            observed_ns: 100,
        };
        let reader = ConfirmationPhase {
            reader_ran: true,
            ..default()
        };
        let row = |bevy, confirmations| Row {
            clock: None,
            bevy,
            pf1: u64::from(bevy),
            marks: [None; 7],
            preparation: [None; 3],
            fixed: None,
            fixed_visits: None,
            confirmations,
        };
        let app = Batch {
            stream: "app",
            start: 7,
            rows: vec![
                row(7, Some((reader, 0))),
                row(
                    8,
                    Some((
                        ConfirmationPhase {
                            first_seen: Some(ConfirmationObservation { tick: 41, ..seen }),
                            first_applied: Some((seen, false, 120)),
                            ..reader
                        },
                        2,
                    )),
                ),
                row(9, Some((reader, 1))),
                row(10, Some((ConfirmationPhase::default(), 0))),
            ],
        };
        let mut bytes = Vec::new();
        write_confirmations(&mut bytes, &app).unwrap();
        let text = String::from_utf8(bytes).unwrap();
        let rows: Vec<_> = text.lines().skip(2).take(4).collect();
        assert!(rows.iter().all(|row| row.split('\t').count() == 14));
        assert_eq!(rows[0].trim_end(), "7\t7\tobserved\t0");
        assert_eq!(
            rows[1],
            "8\t8\tobserved\t2\t3\t41\t9\t100\t3\t42\t9\t100\tadmission\t120"
        );
        assert_eq!(rows[2].trim_end(), "9\t9\tmissing");
        assert_eq!(rows[3].trim_end(), "10\t10\tmissing");
    }
}
