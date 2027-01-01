use std::{
    collections::VecDeque,
    time::{Duration, Instant},
};

use bevy::{app::RunFixedMainLoopSystems, prelude::*};
use lightyear::prelude::server::Server;

use super::sessions::SessionState;

use crate::shared::{
    networking::{TICK_DURATION, TICK_HZ},
    physics::lane::{self, Lane, LaneSet},
};

#[cfg(debug_assertions)]
pub(super) mod solve_probe;

pub(super) mod network_cost;

const INITIAL_X_MM: i32 = -100;
// Leave time for the next network receive and send pass during catch-up.
pub(super) const MAX_TICKS_PER_UPDATE: u32 = 8;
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
    #[cfg(test)]
    pub(crate) fn at(current: u64) -> Self {
        Self {
            current,
            committed: 0,
            due: 0,
        }
    }

    #[cfg(test)]
    pub(crate) fn owing(committed: u64, due: u64) -> Self {
        Self {
            current: committed,
            committed,
            due,
        }
    }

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
    pub source: Option<super::live::CollectedInput>,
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
    pub committed_direction: Option<i32>,
    pub(super) motion_source: Option<super::live::CollectedInput>,
    #[cfg(all(windows, debug_assertions))]
    pub(super) pre_apply_qpc: Option<(i64, i64)>,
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
    frame_time: Option<(Time<Virtual>, Time)>,
    projected: Duration,
    origin: Option<Duration>,
    previous_sample: Option<Duration>,
    paused_elapsed: Duration,
    paused: bool,
}

#[derive(Clone, Copy)]
pub(super) enum DriverMode {
    Shared,
    Solo,
    Unbound,
}

#[derive(Clone, Copy)]
pub(super) struct DriverSample {
    pub(super) phase: SessionState,
    pub(super) mode: DriverMode,
    pub(super) shared_endpoints: usize,
    pub(super) origin: Option<Duration>,
    pub(super) sampled_elapsed: Option<Duration>,
    pub(super) paused_elapsed: Option<Duration>,
    pub(super) paused: Option<bool>,
    pub(super) admitted_visits: u32,
}

/// Installed only with the existing authority update capture.
#[derive(Default, Resource)]
pub(super) struct DriverWitness(pub(super) Option<DriverSample>);

/// Opt in only when constructing a solo authority. A Lightyear server endpoint
/// makes the session shared even if it currently has no clients.
#[derive(Resource, Default)]
pub(in crate::server) struct SoloClock {
    pause_requested: bool,
}

impl SoloClock {
    /// The driver latches the request at its next real-clock sample.
    pub(in crate::server) fn set_paused(&mut self, paused: bool) {
        self.pause_requested = paused;
    }
}

// Installed with the Windows debug authority capture.
#[cfg(all(windows, debug_assertions))]
#[derive(Resource)]
pub(super) struct PreApplyClock(pub(super) i64);

#[derive(Resource, Default)]
struct Effect {
    #[cfg(all(windows, debug_assertions))]
    pre_apply_qpc: Option<(i64, i64)>,
    started: Option<Instant>,
    motion: Option<MotionOutcome>,
    before_x_mm: i32,
    request_id: Option<u64>,
    accepted_direction: Option<Direction>,
    motion_source: Option<super::live::CollectedInput>,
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
    network_cost::register(app);
}

fn spawn_lane(mut commands: Commands) {
    let lane = lane::spawn(&mut commands, INITIAL_X_MM);
    commands.insert_resource(lane);
}

// The real clock owns both debt and phase. Bevy gets only the delta needed
// to serve the admitted steps and leave the projected fraction in its loop.
fn admit_time(
    real: Res<Time<Real>>,
    session: Res<State<SessionState>>,
    mut virtual_time: ResMut<Time<Virtual>>,
    generic_time: Res<Time>,
    mut fixed: ResMut<Time<Fixed>>,
    mut ticks: ResMut<Tick>,
    mut clock: ResMut<Clock>,
    mut solo: Option<ResMut<SoloClock>>,
    shared: Query<(), With<Server>>,
    witness: Option<ResMut<DriverWitness>>,
) {
    let previous_phase = fixed.overstep();
    assert_eq!(previous_phase, clock.projected, "fixed phase drift");
    let count = if *session.get() == SessionState::Open {
        let elapsed = real.elapsed();
        let origin = *clock.origin.get_or_insert(elapsed);
        let previous = clock.previous_sample.replace(elapsed).unwrap_or(elapsed);
        // Charge the preceding interval to the state that was in effect
        // during it. A resume sample closes the last paused interval.
        if clock.paused {
            clock.paused_elapsed += elapsed - previous;
        }
        clock.paused = solo.as_deref_mut().is_some_and(|solo| {
            if !shared.is_empty() {
                solo.set_paused(false);
            }
            solo.pause_requested
        });
        let active_elapsed = elapsed - origin - clock.paused_elapsed;
        let hz = u128::from(TICK_HZ);
        let units = active_elapsed.as_nanos() * hz;
        ticks.due =
            u64::try_from(units / 1_000_000_000).expect("authoritative tick count overflow");
        // Floor only the public Duration projection, never the next sample.
        clock.projected = Duration::from_nanos(((units % 1_000_000_000) / hz) as u64);
        if clock.paused {
            0
        } else {
            ticks.outstanding().min(u64::from(MAX_TICKS_PER_UPDATE)) as u32
        }
    } else {
        0
    };
    clock.frame_time = Some((*virtual_time, *generic_time));
    let target = TICK_DURATION * count + clock.projected;
    // Pausing can cross a tick boundary without serving that tick. Its
    // whole debt remains in Tick, so only reduce the old fractional mirror.
    if target < previous_phase {
        fixed.discard_overstep(previous_phase - target);
    }
    clock
        .fixed_input
        .advance_by(target.saturating_sub(previous_phase));
    *virtual_time = clock.fixed_input;

    if let Some(mut witness) = witness {
        let shared_endpoints = shared.iter().count();
        let mode = if shared_endpoints != 0 {
            DriverMode::Shared
        } else if solo.is_some() {
            DriverMode::Solo
        } else {
            DriverMode::Unbound
        };
        let phase = *session.get();
        let open = phase == SessionState::Open;
        witness.0 = Some(DriverSample {
            phase,
            mode,
            shared_endpoints,
            origin: clock.origin,
            sampled_elapsed: clock.previous_sample.filter(|_| open),
            paused_elapsed: open.then_some(clock.paused_elapsed),
            paused: open.then_some(clock.paused),
            admitted_visits: count,
        });
    }
}

fn restore_frame_time(
    mut virtual_time: ResMut<Time<Virtual>>,
    mut generic_time: ResMut<Time>,
    mut clock: ResMut<Clock>,
) {
    if let Some((frame_time, generic)) = clock.frame_time.take() {
        *virtual_time = frame_time;
        *generic_time = generic;
    }
}

fn begin_tick(
    mut tick: ResMut<Tick>,
    lane: Res<Lane>,
    mut effect: ResMut<Effect>,
    #[cfg(all(windows, debug_assertions))] clock: Option<Res<PreApplyClock>>,
) {
    effect.started = Some(Instant::now());
    #[cfg(all(windows, debug_assertions))]
    {
        effect.pre_apply_qpc = clock.and_then(|clock| {
            crate::shared::diagnostics::h11_qpc().map(|sample| (sample, clock.0))
        });
    }
    tick.current = tick.committed + 1;
    effect.before_x_mm = lane.x_mm();
    effect.request_id = None;
    effect.accepted_direction = None;
    effect.motion_source = None;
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
            effect.accepted_direction = Some(motion.direction);
            effect.motion_source = motion.source;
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
    recorder: Option<Res<crate::shared::diagnostics::Recorder>>,
    mut pending: ResMut<network_cost::PendingTicks>,
) {
    let contact = lane.contact();
    let critical_work = effect
        .started
        .expect("Collect must start the fixed tick")
        .elapsed();
    // Stamped now, written after this update's send with the network time added.
    if let Some(recorder) = recorder.as_deref() {
        use crate::shared::diagnostics::{Link, LinkPhase, Metric, Sample, Tick as TickSample};
        pending.hold(
            recorder.elapsed(),
            Sample::Tick(TickSample {
                tick: tick.committed,
                scheduled: tick.due,
                completed: tick.committed,
                debt: tick.outstanding(),
                critical_work: Metric::Measured(critical_work),
            }),
        );
        if let Some(request_id) = effect.request_id {
            pending.hold(
                recorder.elapsed(),
                Sample::Link(Link {
                    phase: LinkPhase::EffectCommitted,
                    epoch: None,
                    input_sequence: None,
                    request_id: Some(request_id),
                    tick: Some(tick.committed),
                    frame: None,
                }),
            );
        }
    }
    if trace.records.len() == TRACE_CAPACITY {
        trace.records.pop_front();
        trace.dropped += 1;
    }
    trace.records.push_back(TickRecord {
        tick: tick.committed,
        request_id: effect.request_id,
        committed_direction: effect.accepted_direction.map(Direction::lane_direction),
        motion_source: effect.motion_source,
        #[cfg(all(windows, debug_assertions))]
        pre_apply_qpc: effect.pre_apply_qpc,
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

#[cfg(test)]
mod step_control {
    use super::*;
    use bevy::time::TimeUpdateStrategy;
    use bevy_rapier2d::prelude as p2;
    use bevy_rapier3d::prelude as p3;
    use lightyear::core::{tick::TickDuration, timeline::LocalTimeline};

    const PERIOD: Duration = Duration::from_nanos(16_666_667);
    const SOLVE_DT: f32 = 1.0 / 60.0;

    #[derive(Resource)]
    struct StepCounts {
        timeline_origin: u32,
        visits: u64,
        solves_2d: u64,
        solves_3d: u64,
    }

    fn check_pre_step(
        fixed: Res<Time<Fixed>>,
        generic: Res<Time>,
        lightyear: Res<TickDuration>,
        mode_2d: Res<p2::TimestepMode>,
        mode_3d: Res<p3::TimestepMode>,
        context_2d: Single<&p2::RapierContextSimulation, With<p2::DefaultRapierContext>>,
        context_3d: Single<&p3::RapierContextSimulation, With<p3::DefaultRapierContext>>,
    ) {
        assert_eq!(fixed.timestep(), PERIOD);
        assert_eq!(fixed.delta(), PERIOD);
        assert_eq!(generic.delta(), PERIOD);
        assert_eq!(lightyear.0, PERIOD);
        assert!(matches!(*mode_2d, p2::TimestepMode::Fixed { dt, substeps: 1 } if dt == SOLVE_DT));
        assert!(matches!(*mode_3d, p3::TimestepMode::Fixed { dt, substeps: 1 } if dt == SOLVE_DT));
        assert_eq!(context_2d.integration_parameters.dt, SOLVE_DT);
        assert_eq!(context_3d.integration_parameters.dt, SOLVE_DT);
    }

    fn observe_fixed_last(
        tick: Res<Tick>,
        timeline: Res<LocalTimeline>,
        mut counts: ResMut<StepCounts>,
    ) {
        counts.visits += 1;
        assert_eq!(
            counts.visits,
            tick.committed(),
            "FixedLast visit {}",
            counts.visits
        );
        assert_eq!(
            counts.solves_2d, counts.visits,
            "2D solve at visit {}",
            counts.visits
        );
        assert_eq!(
            counts.solves_3d, counts.visits,
            "3D solve at visit {}",
            counts.visits
        );
        assert_eq!(
            u64::from(timeline.tick().0.wrapping_sub(counts.timeline_origin)),
            counts.visits,
            "Lightyear tick at visit {}",
            counts.visits,
        );
    }

    #[derive(Component)]
    struct Probe2d;

    #[derive(Component)]
    struct Probe3d;

    // Independent oracle: 0.6 m/s at 60 Hz advances 10 mm per solve.
    const METRES_PER_SOLVE: f32 = 0.010;

    fn observe_solve(
        tick: Res<Tick>,
        context_2d: Single<&p2::RapierContextSimulation, With<p2::DefaultRapierContext>>,
        context_3d: Single<&p3::RapierContextSimulation, With<p3::DefaultRapierContext>>,
        probe_2d: Single<&Transform, With<Probe2d>>,
        probe_3d: Single<&Transform, With<Probe3d>>,
        mut counts: ResMut<StepCounts>,
    ) {
        assert_eq!(
            context_2d.step_stats().num_steps,
            1,
            "2D tick {}",
            tick.committed()
        );
        assert_eq!(
            context_3d.step_stats().num_steps,
            1,
            "3D tick {}",
            tick.committed()
        );
        counts.solves_2d += context_2d.step_stats().num_steps as u64;
        counts.solves_3d += context_3d.step_stats().num_steps as u64;
        assert_eq!(context_2d.integration_parameters.dt, SOLVE_DT);
        assert_eq!(context_3d.integration_parameters.dt, SOLVE_DT);
        let expected = tick.committed() as f32 * METRES_PER_SOLVE;
        assert!(
            (probe_2d.translation.x - expected).abs() < 1e-5,
            "2D tick {}",
            tick.committed()
        );
        assert!(
            (probe_3d.translation.x - expected).abs() < 1e-5,
            "3D tick {}",
            tick.committed()
        );
    }

    fn headless_app() -> App {
        crate::server::app(crate::runtime::addon_host::Selection {
            experience: "movement".into(),
            mode: Some("movement".into()),
            client: Vec::new(),
            server: Vec::new(),
        })
    }

    include!("cases/headless_authority_solves_each_active_space_once_per_committed_tick.rs");
}
