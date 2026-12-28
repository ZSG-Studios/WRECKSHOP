use std::{
    collections::VecDeque,
    time::{Duration, Instant},
};

use bevy::{app::RunFixedMainLoopSystems, prelude::*};

use super::sessions::SessionState;

use crate::shared::{
    networking::{TICK_DURATION, TICK_HZ},
    physics::lane::{self, Lane, LaneSet},
};

const INITIAL_X_MM: i32 = -100;
// Leave time for the next network receive and send pass during catch-up.
const MAX_TICKS_PER_UPDATE: u32 = 8;
const TRACE_CAPACITY: usize = 4096;

#[derive(SystemSet, Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Phase {
    Collect,
    Prepare,
    Decide,
    Simulate,
    Finish,
    Publish,
}

#[derive(SystemSet, Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub(super) struct RecordTick;

#[derive(Resource, Default)]
pub struct Tick {
    current: u64,
    committed: u64,
    due: u64,
}

impl Tick {
    pub fn current(&self) -> u64 {
        self.current
    }

    pub fn committed(&self) -> u64 {
        self.committed
    }

    pub fn outstanding(&self) -> u64 {
        self.due.saturating_sub(self.committed)
    }
}

#[derive(Debug, Clone, Copy)]
pub(in crate::server) enum Direction {
    Left,
    Stationary,
    Right,
}

impl Direction {
    fn lane_direction(self) -> i32 {
        match self {
            Self::Left => -1,
            Self::Stationary => 0,
            Self::Right => 1,
        }
    }
}

/// Emitted by the authority adapter in Decide after accepting a v2 reply.
/// This message is an effect handoff, not a worker or transport message.
#[derive(Message)]
pub(in crate::server) struct AcceptedMotion {
    pub tick: u64,
    pub request_id: u64,
    pub direction: Direction,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MotionOutcome {
    NoAcceptedReply,
    Queued,
    ConflictingEffects,
    LaneUnavailable,
}

#[derive(Debug, Clone, Copy)]
pub struct TickRecord {
    pub tick: u64,
    pub request_id: Option<u64>,
    pub motion: MotionOutcome,
    pub before_x_mm: i32,
    pub after_x_mm: i32,
    pub began: bool,
    pub ended: bool,
    pub overlapping: bool,
    pub scheduled: u64,
    pub debt: u64,
    pub critical_work: Duration,
}

#[derive(Resource, Default)]
pub struct Trace {
    records: VecDeque<TickRecord>,
    dropped: u64,
}

impl Trace {
    pub fn records(&self) -> &VecDeque<TickRecord> {
        &self.records
    }

    pub fn dropped(&self) -> u64 {
        self.dropped
    }
}

#[derive(Resource, Default)]
struct Clock {
    fixed_input: Time<Virtual>,
    frame_time: Option<Time<Virtual>>,
    origin: Option<Duration>,
}

#[derive(Resource, Default)]
struct Effect {
    started: Option<Instant>,
    motion: Option<MotionOutcome>,
    before_x_mm: i32,
    request_id: Option<u64>,
}

pub(super) fn register(app: &mut App) {
    app.insert_resource(Time::<Fixed>::from_duration(TICK_DURATION))
        .init_resource::<Clock>()
        .init_resource::<Tick>()
        .init_resource::<Effect>()
        .init_resource::<Trace>()
        .add_message::<AcceptedMotion>()
        .add_systems(OnEnter(SessionState::Open), spawn_lane)
        .configure_sets(
            FixedUpdate,
            (
                Phase::Collect,
                Phase::Prepare,
                Phase::Decide,
                Phase::Simulate,
                Phase::Finish,
                Phase::Publish,
            )
                .chain(),
        )
        .configure_sets(
            FixedUpdate,
            (
                Phase::Simulate.before(LaneSet::Apply),
                Phase::Finish.after(LaneSet::Finish),
            ),
        )
        .add_systems(
            RunFixedMainLoop,
            (
                admit_time
                    .after(RunFixedMainLoopSystems::BeforeFixedMainLoop)
                    .before(RunFixedMainLoopSystems::FixedMainLoop),
                restore_frame_time
                    .after(RunFixedMainLoopSystems::FixedMainLoop)
                    .before(RunFixedMainLoopSystems::AfterFixedMainLoop),
            ),
        )
        .add_systems(
            FixedUpdate,
            (
                begin_tick.before(Phase::Collect),
                queue_motion.in_set(Phase::Simulate),
                commit_tick.after(Phase::Finish).before(Phase::Publish),
            ),
        )
        .add_systems(FixedPostUpdate, record_tick.in_set(RecordTick));
}

fn spawn_lane(mut commands: Commands) {
    let lane = lane::spawn(&mut commands, INITIAL_X_MM);
    commands.insert_resource(lane);
}

// Admit exact rational 60 Hz intervals from the real elapsed clock. Only the
// input to Bevy's fixed loop uses whole fixed periods. Real and frame time are
// untouched outside that loop; unadmitted periods remain due on the next pass.
fn admit_time(
    real: Res<Time<Real>>,
    session: Res<State<SessionState>>,
    mut virtual_time: ResMut<Time<Virtual>>,
    mut ticks: ResMut<Tick>,
    mut clock: ResMut<Clock>,
) {
    let count = if *session.get() == SessionState::Open {
        let elapsed = real.elapsed();
        let origin = *clock.origin.get_or_insert(elapsed);
        ticks.due =
            u64::try_from((elapsed - origin).as_nanos() * u128::from(TICK_HZ) / 1_000_000_000)
                .expect("authoritative tick count overflow");
        ticks.outstanding().min(u64::from(MAX_TICKS_PER_UPDATE)) as u32
    } else {
        0
    };
    clock.frame_time = Some(*virtual_time);
    clock.fixed_input.advance_by(TICK_DURATION * count);
    *virtual_time = clock.fixed_input;
}

fn restore_frame_time(
    mut virtual_time: ResMut<Time<Virtual>>,
    mut generic_time: ResMut<Time>,
    mut clock: ResMut<Clock>,
) {
    if let Some(frame_time) = clock.frame_time.take() {
        *virtual_time = frame_time;
        *generic_time = frame_time.as_generic();
    }
}

fn begin_tick(mut tick: ResMut<Tick>, lane: Res<Lane>, mut effect: ResMut<Effect>) {
    effect.started = Some(Instant::now());
    tick.current = tick.committed + 1;
    effect.before_x_mm = lane.x_mm();
    effect.request_id = None;
    effect.motion = None;
}

fn queue_motion(
    tick: Res<Tick>,
    mut input: MessageReader<AcceptedMotion>,
    mut lane: ResMut<Lane>,
    mut effect: ResMut<Effect>,
) {
    let mut current = input.read().filter(|motion| motion.tick == tick.current);
    let first = current.next();
    // Conflicting effect handoffs are an integration fault. Never select a
    // winner here: the authority adapter must settle contention before Decide.
    let extra = current.count();
    effect.motion = Some(match first {
        None => MotionOutcome::NoAcceptedReply,
        Some(_) if extra != 0 => MotionOutcome::ConflictingEffects,
        Some(motion) if lane.queue_step(motion.direction.lane_direction()) => {
            effect.request_id = Some(motion.request_id);
            MotionOutcome::Queued
        }
        Some(_) => MotionOutcome::LaneUnavailable,
    });
}

fn commit_tick(mut tick: ResMut<Tick>) {
    tick.committed = tick.current;
}

fn record_tick(
    tick: Res<Tick>,
    lane: Res<Lane>,
    effect: Res<Effect>,
    mut trace: ResMut<Trace>,
    mut recorder: Option<ResMut<crate::shared::diagnostics::Recorder>>,
) {
    let contact = lane.contact();
    let critical_work = effect
        .started
        .expect("Collect must start the fixed tick")
        .elapsed();
    if let Some(recorder) = recorder.as_deref_mut() {
        use crate::shared::diagnostics::{Link, LinkPhase, Metric, Sample, Tick as TickSample};
        recorder.record(Sample::Tick(TickSample {
            tick: tick.committed,
            scheduled: tick.due,
            completed: tick.committed,
            debt: tick.outstanding(),
            critical_work: Metric::Measured(critical_work),
        }));
        if let Some(request_id) = effect.request_id {
            recorder.record(Sample::Link(Link {
                phase: LinkPhase::EffectCommitted,
                epoch: None,
                input_sequence: None,
                request_id: Some(request_id),
                tick: Some(tick.committed),
                frame: None,
            }));
        }
    }
    if trace.records.len() == TRACE_CAPACITY {
        trace.records.pop_front();
        trace.dropped += 1;
    }
    trace.records.push_back(TickRecord {
        tick: tick.committed,
        request_id: effect.request_id,
        motion: effect
            .motion
            .expect("Simulate must settle the effect handoff"),
        before_x_mm: effect.before_x_mm,
        after_x_mm: lane.x_mm(),
        began: contact.began,
        ended: contact.ended,
        overlapping: contact.overlapping,
        scheduled: tick.due,
        debt: tick.outstanding(),
        critical_work,
    });
}
