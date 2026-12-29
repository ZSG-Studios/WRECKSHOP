//! Recent app/render boundaries for a supervised EarlyMovement client error.

use std::{
    collections::VecDeque,
    sync::{
        Arc, Mutex,
        atomic::{AtomicU64, Ordering},
        mpsc::{Receiver, SyncSender, sync_channel},
    },
    time::Instant,
};

use bevy::{
    diagnostic::{FrameCount, update_frame_count},
    prelude::*,
    render::{
        Extract, ExtractSchedule, Render, RenderApp, RenderSystems,
        view::window::{ExtractedWindow, create_surfaces, prepare_windows},
    },
    window::PrimaryWindow,
    winit::WinitUpdateObservation,
};

use super::super::play::{
    FrameControlSample, FrameControlSampleSet,
    capture::{Capture, FrameCaptureSampleSet},
};

const HISTORY: usize = 8;

#[derive(Resource)]
pub(super) struct Armed;

#[derive(Clone, Copy, PartialEq, Eq)]
struct FrameKey {
    bevy: u32,
    pf1: u64,
    epoch: u64,
}

impl FrameKey {
    fn current(
        frame: u32,
        sample: Option<&FrameControlSample>,
        capture: Option<&Capture>,
    ) -> Option<Self> {
        let sample = sample.filter(|sample| sample.bevy_frame == frame)?;
        let epoch = sample.epoch?;
        let (pf1, status) = capture?.render_frame_key(epoch, sample.confirmed?.tick)?;
        (pf1 == sample.pf1_frame && status == "queued").then_some(Self {
            bevy: frame,
            pf1,
            epoch,
        })
    }
}

#[derive(Clone, Copy)]
struct AppRow {
    bevy: u32,
    key: Option<FrameKey>,
    runner: WinitUpdateObservation,
    primary: Option<Entity>,
    first_ns: Option<u128>,
    last_ns: u128,
    window: Option<(bool, [u32; 2])>,
}

struct RenderRow {
    key: FrameKey,
    extract_ns: u128,
    before_windows_ns: Option<u128>,
    after_windows_ns: Option<u128>,
    primary_acquired: Option<bool>,
    render_return_ns: u128,
}

#[derive(Resource)]
struct AppHistory {
    origin: Instant,
    first: Option<(u32, u128)>,
    app: VecDeque<AppRow>,
    render: VecDeque<RenderRow>,
    // Last drains normally. Extraction can pick up a prior render after an error.
    incoming: Mutex<Receiver<RenderRow>>,
    dropped: Arc<AtomicU64>,
    error_bevy: Option<u32>,
}

#[derive(Resource)]
struct RenderHistory {
    origin: Instant,
    pending: Option<RenderRow>,
    outgoing: SyncSender<RenderRow>,
    dropped: Arc<AtomicU64>,
}

pub(super) fn install(app: &mut App) {
    let Some(render) = app.get_sub_app_mut(RenderApp) else {
        return;
    };
    let origin = Instant::now();
    let dropped = Arc::new(AtomicU64::new(0));
    let (outgoing, incoming) = sync_channel(HISTORY);
    render
        .insert_resource(RenderHistory {
            origin,
            pending: None,
            outgoing,
            dropped: dropped.clone(),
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
                render_return
                    .after(RenderSystems::Render)
                    .before(RenderSystems::Cleanup),
            ),
        );
    app.init_resource::<WinitUpdateObservation>();
    app.insert_resource(AppHistory {
        origin,
        first: None,
        app: VecDeque::with_capacity(HISTORY),
        render: VecDeque::with_capacity(HISTORY),
        incoming: Mutex::new(incoming),
        dropped,
        error_bevy: None,
    })
    .add_systems(First, app_first)
    .add_systems(
        Last,
        app_last
            .after(update_frame_count)
            .after(FrameControlSampleSet)
            .after(FrameCaptureSampleSet),
    );
}

fn keep_recent<T>(history: &mut VecDeque<T>, row: T) {
    if history.len() == HISTORY {
        history.pop_front();
    }
    history.push_back(row);
}

fn app_first(frame: Res<FrameCount>, mut history: ResMut<AppHistory>) {
    history.first = Some((frame.0.wrapping_add(1), history.origin.elapsed().as_nanos()));
}

fn app_last(
    frame: Res<FrameCount>,
    sample: Option<Res<FrameControlSample>>,
    capture: Option<Res<Capture>>,
    window: Query<(Entity, &Window), With<PrimaryWindow>>,
    runner: Res<WinitUpdateObservation>,
    mut exits: MessageReader<AppExit>,
    mut history: ResMut<AppHistory>,
) {
    let history = &mut *history;
    let last_ns = history.origin.elapsed().as_nanos();
    let first_ns = history
        .first
        .take()
        .filter(|(bevy, _)| *bevy == frame.0)
        .map(|(_, stamp)| stamp);
    let key = FrameKey::current(frame.0, sample.as_deref(), capture.as_deref());
    let primary = window.single().ok();
    let window = primary.map(|(_, window)| {
        (
            window.focused,
            [window.physical_width(), window.physical_height()],
        )
    });
    keep_recent(
        &mut history.app,
        AppRow {
            bevy: frame.0,
            key,
            runner: *runner,
            primary: primary.map(|(entity, _)| entity),
            first_ns,
            last_ns,
            window,
        },
    );
    let incoming = history.incoming.get_mut().expect("late frame receiver poisoned");
    for row in incoming.try_iter().take(HISTORY) {
        keep_recent(&mut history.render, row);
    }
    let failed = exits.read().any(AppExit::is_error);
    if !failed || history.error_bevy.is_some() {
        return;
    }
    history.error_bevy = Some(frame.0);
    let dropped = history.dropped.load(Ordering::Relaxed);
    eprintln!(
        "client_late_frame_history error_bevy={} app_rows={} render_rows={} render_rows_dropped={dropped}",
        frame.0,
        history.app.len(),
        history.render.len(),
    );
    for row in &history.app {
        let render = row
            .key
            .and_then(|key| history.render.iter().find(|render| render.key == key));
        let pf1 = row.key.map(|key| key.pf1);
        let epoch = row.key.map(|key| key.epoch);
        let before_windows_ns = render.and_then(|row| row.before_windows_ns);
        let after_windows_ns = render.and_then(|row| row.after_windows_ns);
        let primary_acquired = render.and_then(|row| row.primary_acquired);
        let extract_ns = render.map(|row| row.extract_ns);
        let render_return_ns = render.map(|row| row.render_return_ns);
        eprintln!(
            "client_late_frame bevy={} pf1={pf1:?} epoch={epoch:?} first_ns={:?} last_ns={} focus_extent={:?} extract_ns={extract_ns:?} before_windows_ns={before_windows_ns:?} after_windows_ns={after_windows_ns:?} primary_acquired={primary_acquired:?} render_return_ns={render_return_ns:?}",
            row.bevy, row.first_ns, row.last_ns, row.window,
        );
        // Last can only see returns from earlier updates. Join by the recorded
        // ordinal, never by assuming the immediately preceding frame returned.
        let elapsed = |at: Instant| at.checked_duration_since(history.origin).map(|d| d.as_nanos());
        let dispatch = row.runner.entered.map(|_| row.runner.ordinal);
        let redraw_primary = row
            .runner
            .redraw
            .zip(row.primary)
            .map(|((window, _), primary)| window == primary);
        let redraw_ns = row.runner.redraw.and_then(|(_, at)| elapsed(at));
        let update_ns = row.runner.entered.and_then(elapsed);
        let returned = row.runner.returned.map(|(ordinal, _)| ordinal);
        let return_ns = row.runner.returned.and_then(|(_, at)| elapsed(at));
        eprintln!(
            "client_late_runner bevy={} pf1={pf1:?} epoch={epoch:?} dispatch={dispatch:?} redraw_primary={redraw_primary:?} redraw_ns={redraw_ns:?} update_ns={update_ns:?} returned_dispatch={returned:?} app_return_ns={return_ns:?}",
            row.bevy,
        );
    }
}

fn extract(
    frame: Extract<Res<FrameCount>>,
    sample: Extract<Option<Res<FrameControlSample>>>,
    capture: Extract<Option<Res<Capture>>>,
    app: Extract<Res<AppHistory>>,
    mut history: ResMut<RenderHistory>,
) {
    // A pipelined render can finish after the error frame's Last drain.
    // At extraction its preceding Render schedule has returned. Keep the
    // original error snapshot and report only newly available matched rows.
    if app.error_bevy == Some(frame.0)
        && let Ok(incoming) = app.incoming.try_lock()
    {
        for row in incoming.try_iter().take(HISTORY) {
            if !app.app.iter().any(|a| a.key == Some(row.key))
                || app.render.iter().any(|r| r.key == row.key)
            {
                continue;
            }
            eprintln!(
                "client_late_render_tail error_bevy={} bevy={} pf1={} epoch={} extract_ns={} before_windows_ns={:?} after_windows_ns={:?} primary_acquired={:?} render_return_ns={}",
                frame.0,
                row.key.bevy, row.key.pf1, row.key.epoch,
                row.extract_ns, row.before_windows_ns, row.after_windows_ns,
                row.primary_acquired, row.render_return_ns,
            );
        }
    }
    history.pending = FrameKey::current(frame.0, sample.as_deref(), capture.as_deref()).map(|key| RenderRow {
        key,
        extract_ns: history.origin.elapsed().as_nanos(),
        before_windows_ns: None,
        after_windows_ns: None,
        primary_acquired: None,
        render_return_ns: 0,
    });
}

fn before_windows(mut history: ResMut<RenderHistory>) {
    let stamp = history.origin.elapsed().as_nanos();
    if let Some(row) = &mut history.pending {
        row.before_windows_ns = Some(stamp);
    }
}

fn after_windows(
    mut history: ResMut<RenderHistory>,
    primary: Query<&ExtractedWindow, With<PrimaryWindow>>,
) {
    let stamp = history.origin.elapsed().as_nanos();
    if let Some(row) = &mut history.pending {
        row.after_windows_ns = Some(stamp);
        row.primary_acquired = primary
            .single()
            .ok()
            .map(|window| window.swap_chain_texture.is_some());
    }
}

fn render_return(mut history: ResMut<RenderHistory>) {
    let stamp = history.origin.elapsed().as_nanos();
    if let Some(mut row) = history.pending.take() {
        row.render_return_ns = stamp;
        if history.outgoing.try_send(row).is_err() {
            history.dropped.fetch_add(1, Ordering::Relaxed);
        }
    }
}
