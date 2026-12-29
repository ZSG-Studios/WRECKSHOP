use std::time::{Duration, Instant};

use bevy::{app::RunFixedMainLoopSystems, prelude::*};
use bevy_rapier2d::prelude::PhysicsSet as PhysicsSet2d;
use bevy_rapier3d::prelude::PhysicsSet;
use lightyear::{
    core::timeline::LocalTimeline,
    prelude::{MessageSystems, ReplicationSystems},
};

use crate::{
    server::simulation::{DriverSample, DriverWitness, MAX_TICKS_PER_UPDATE},
    shared::{networking::NetworkSet, physics::lane::LaneSet},
};

#[cfg(debug_assertions)]
use crate::server::simulation::solve_probe::{ProbeCapture, ProbeError, ProbeSample};

use super::{Exchange, Phase, Sink, Tick, WorkerResult, publish};

const FIXED_SAMPLE_CAPACITY: usize = MAX_TICKS_PER_UPDATE as usize;

#[derive(Clone, Copy, Default)]
pub(super) struct FixedPhases {
    pub(super) tick: Option<u64>,
    pub(super) timeline_tick: Option<u32>,
    pub(super) begin: Option<u64>,
    pub(super) collect_end: Option<u64>,
    pub(super) prepare_end: Option<u64>,
    pub(super) exchange_end: Option<u64>,
    pub(super) exchange_results: Option<usize>,
    pub(super) decide_end: Option<u64>,
    pub(super) simulate_end: Option<u64>,
    pub(super) writeback_2d_end: Option<u64>,
    pub(super) step_3d_end: Option<u64>,
    pub(super) writeback_3d_end: Option<u64>,
    pub(super) finish_end: Option<u64>,
    pub(super) publish_end: Option<u64>,
    pub(super) end: Option<u64>,
    #[cfg(debug_assertions)]
    pub(super) probes: FixedProbes,
}

#[cfg(debug_assertions)]
#[derive(Clone, Copy)]
pub(super) struct ProbeValue {
    pub(super) context_entity: u64,
    pub(super) probe_entity: u64,
    pub(super) body_handle: [u32; 2],
    pub(super) x_metres: f32,
    pub(super) last_reported_substeps: u64,
}

#[cfg(debug_assertions)]
impl From<ProbeSample> for ProbeValue {
    fn from(sample: ProbeSample) -> Self {
        Self {
            context_entity: sample.context_entity,
            probe_entity: sample.probe_entity,
            body_handle: sample.body_handle,
            x_metres: sample.x_metres,
            last_reported_substeps: sample.last_reported_substeps,
        }
    }
}

#[cfg(debug_assertions)]
#[derive(Clone, Copy)]
pub(super) struct ProbePoint {
    pub(super) offset_ns: Option<u64>,
    pub(super) sample: ProbeValue,
}

#[cfg(debug_assertions)]
#[derive(Clone, Copy, Default)]
pub(super) struct FixedProbes {
    pub(super) before_2d: Option<ProbePoint>,
    pub(super) after_2d: Option<ProbePoint>,
    pub(super) before_3d: Option<ProbePoint>,
    pub(super) after_3d: Option<ProbePoint>,
}

#[cfg(debug_assertions)]
#[derive(Clone, Copy, Default)]
pub(super) struct ProbePair {
    pub(super) two_d: Option<ProbeValue>,
    pub(super) three_d: Option<ProbeValue>,
}

#[cfg(debug_assertions)]
pub(super) struct UpdateProbes {
    #[cfg(target_os = "windows")]
    pub(super) h11_qpc: Option<[i64; 2]>,
    #[cfg(target_os = "windows")]
    pub(super) h11_hold_ns: Option<[u64; 3]>,
    pub(super) armed: bool,
    pub(super) before: ProbePair,
    pub(super) after: ProbePair,
}

#[cfg(debug_assertions)]
#[derive(Resource)]
struct SolverProbe(Option<ProbeCapture>);

#[cfg(debug_assertions)]
fn arm_probe(world: &mut World) {
    let capture = ProbeCapture::arm(world).ok();
    world.insert_resource(SolverProbe(capture));
}

#[cfg(debug_assertions)]
fn read_probe(
    world: &World,
    sample: fn(&ProbeCapture, &World) -> Result<ProbeSample, ProbeError>,
) -> Option<ProbeValue> {
    let capture = world.get_resource::<SolverProbe>()?.0.as_ref()?;
    sample(capture, world).ok().map(ProbeValue::from)
}

#[cfg(debug_assertions)]
fn probe_pair(world: &World) -> ProbePair {
    let snapshot = world
        .get_resource::<SolverProbe>()
        .and_then(|probe| probe.0.as_ref())
        .and_then(|probe| probe.snapshot(world).ok());
    match snapshot {
        Some(snapshot) => ProbePair {
            two_d: Some(snapshot.two_d.into()),
            three_d: Some(snapshot.three_d.into()),
        },
        None => ProbePair::default(),
    }
}

#[cfg(debug_assertions)]
fn observe_probe(
    world: &mut World,
    sample: fn(&ProbeCapture, &World) -> Result<ProbeSample, ProbeError>,
    field: impl FnOnce(&mut FixedProbes) -> &mut Option<ProbePoint>,
) {
    let offset_ns = world.resource::<Boundaries>().offset();
    let point = read_probe(world, sample).map(|sample| ProbePoint { offset_ns, sample });
    let mut boundaries = world.resource_mut::<Boundaries>();
    if let Some(fixed) = boundaries.active_fixed() {
        *field(&mut fixed.probes) = point;
    }
}

#[cfg(debug_assertions)]
fn probe_2d_before(world: &mut World) {
    observe_probe(world, ProbeCapture::sample_2d, |probe| &mut probe.before_2d);
}

#[cfg(debug_assertions)]
fn probe_2d_after(world: &mut World) {
    observe_probe(world, ProbeCapture::sample_2d, |probe| &mut probe.after_2d);
}

#[cfg(debug_assertions)]
fn probe_3d_before(world: &mut World) {
    observe_probe(world, ProbeCapture::sample_3d, |probe| &mut probe.before_3d);
}

#[cfg(debug_assertions)]
fn probe_3d_after(world: &mut World) {
    observe_probe(world, ProbeCapture::sample_3d, |probe| &mut probe.after_3d);
}

#[derive(Default, Resource)]
struct Boundaries {
    receive_end: Option<Instant>,
    fixed_before: Option<Instant>,
    fixed_after: Option<Instant>,
    send_end: Option<Instant>,
    start: Option<Instant>,
    fixed_started: usize,
    fixed_finished: usize,
    fixed_phases: [FixedPhases; FIXED_SAMPLE_CAPACITY],
}

impl Boundaries {
    fn active_fixed(&mut self) -> Option<&mut FixedPhases> {
        self.fixed_started
            .checked_sub(1)
            .and_then(|index| self.fixed_phases.get_mut(index))
    }

    fn offset(&self) -> Option<u64> {
        let elapsed = Instant::now().checked_duration_since(self.start?)?;
        u64::try_from(elapsed.as_nanos()).ok()
    }

    fn mark(&mut self, field: impl FnOnce(&mut FixedPhases) -> &mut Option<u64>) {
        let offset = self.offset();
        if let Some(fixed) = self.active_fixed() {
            *field(fixed) = offset;
        }
    }
}

pub(super) fn install(app: &mut App) {
    app.init_resource::<Boundaries>()
        .init_resource::<DriverWitness>()
        .add_systems(
            PreUpdate,
            receive_end
                .after(NetworkSet::Receive)
                .after(MessageSystems::Receive)
                .after(ReplicationSystems::Receive),
        )
        .add_systems(
            RunFixedMainLoop,
            (
                fixed_before
                    .after(RunFixedMainLoopSystems::BeforeFixedMainLoop)
                    .before(RunFixedMainLoopSystems::FixedMainLoop),
                fixed_after
                    .after(RunFixedMainLoopSystems::FixedMainLoop)
                    .before(RunFixedMainLoopSystems::AfterFixedMainLoop),
            ),
        )
        .add_systems(FixedFirst, fixed_begin)
        .add_systems(
            FixedUpdate,
            (
                collect_end.after(Phase::Collect).before(Phase::Prepare),
                prepare_end.after(Phase::Prepare).before(Exchange),
                exchange_end.after(Exchange).before(Phase::Decide),
                decide_end.after(Phase::Decide).before(Phase::Simulate),
                simulate_end.after(Phase::Simulate).before(LaneSet::Apply),
                writeback_2d_end
                    .after(PhysicsSet2d::Writeback)
                    .before(PhysicsSet::SyncBackend),
                step_3d_end
                    .after(PhysicsSet::StepSimulation)
                    .before(PhysicsSet::Writeback),
                writeback_3d_end
                    .after(PhysicsSet::Writeback)
                    .before(LaneSet::Finish),
                finish_end.after(Phase::Finish).before(Phase::Publish),
                publish_end.after(publish),
            ),
        )
        .add_systems(FixedLast, fixed_end)
        .add_systems(
            PostUpdate,
            send_end
                .after(NetworkSet::Send)
                .after(MessageSystems::Send)
                .after(ReplicationSystems::Send),
        );
    #[cfg(debug_assertions)]
    app.add_systems(PostStartup, arm_probe).add_systems(
        FixedUpdate,
        (
            probe_2d_before
                .after(PhysicsSet2d::SyncBackend)
                .before(PhysicsSet2d::StepSimulation),
            probe_2d_after
                .after(PhysicsSet2d::StepSimulation)
                .before(PhysicsSet2d::Writeback),
            probe_3d_before
                .after(PhysicsSet::SyncBackend)
                .before(PhysicsSet::StepSimulation),
            probe_3d_after
                .after(PhysicsSet::StepSimulation)
                .before(PhysicsSet::Writeback)
                .before(step_3d_end),
        ),
    );
}

fn receive_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.receive_end = Some(Instant::now());
}

fn fixed_before(mut boundaries: ResMut<Boundaries>) {
    boundaries.fixed_before = Some(Instant::now());
}

fn fixed_after(mut boundaries: ResMut<Boundaries>) {
    boundaries.fixed_after = Some(Instant::now());
}

fn send_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.send_end = Some(Instant::now());
}

fn fixed_begin(mut boundaries: ResMut<Boundaries>) {
    boundaries.fixed_started += 1;
    boundaries.mark(|fixed| &mut fixed.begin);
}

fn collect_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.collect_end);
}

fn prepare_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.prepare_end);
}

fn exchange_end(
    tick: Res<Tick>,
    mut results: MessageReader<WorkerResult>,
    mut boundaries: ResMut<Boundaries>,
) {
    let count = results
        .read()
        .filter(|result| result.tick == tick.current())
        .count();
    boundaries.mark(|fixed| &mut fixed.exchange_end);
    if let Some(fixed) = boundaries.active_fixed() {
        fixed.exchange_results = Some(count);
    }
}

fn decide_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.decide_end);
}

fn simulate_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.simulate_end);
}

fn writeback_2d_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.writeback_2d_end);
}

fn step_3d_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.step_3d_end);
}

fn writeback_3d_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.writeback_3d_end);
}

fn finish_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.finish_end);
}

fn publish_end(mut boundaries: ResMut<Boundaries>) {
    boundaries.mark(|fixed| &mut fixed.publish_end);
}

fn fixed_end(tick: Res<Tick>, timeline: Res<LocalTimeline>, mut boundaries: ResMut<Boundaries>) {
    boundaries.fixed_finished += 1;
    boundaries.mark(|fixed| &mut fixed.end);
    if let Some(fixed) = boundaries.active_fixed() {
        fixed.tick = Some(tick.current());
        fixed.timeline_tick = Some(timeline.tick().0);
    }
}

pub(super) struct Update {
    pub(super) start_ns: Option<u64>,
    pub(super) start_interval_ns: Option<u128>,
    pub(super) receive_end_offset_ns: Option<u128>,
    pub(super) fixed_before_offset_ns: Option<u128>,
    pub(super) fixed_after_offset_ns: Option<u128>,
    pub(super) send_end_offset_ns: Option<u128>,
    pub(super) update_end_offset_ns: u128,
    pub(super) sleep_requested_ns: Option<u128>,
    pub(super) sleep_actual_ns: Option<u128>,
    pub(super) due: u64,
    pub(super) committed_before: u64,
    pub(super) committed_after: u64,
    pub(super) timeline_before: u32,
    pub(super) timeline_after: u32,
    pub(super) fixed_started: usize,
    pub(super) fixed_finished: usize,
    pub(super) fixed_phases: Box<[FixedPhases]>,
    pub(super) real_before_ns: u128,
    pub(super) real_after_ns: u128,
    pub(super) overstep_before_ns: u128,
    pub(super) overstep_after_ns: u128,
    pub(super) driver: Option<DriverSample>,
    #[cfg(debug_assertions)]
    pub(super) probes: Box<UpdateProbes>,
}

#[derive(Default)]
pub(super) struct Run {
    #[cfg(all(debug_assertions, target_os = "windows"))]
    plan: Option<h11::Plan>,
    #[cfg(all(debug_assertions, target_os = "windows"))]
    hold: Option<h11::Hold>,
    #[cfg(all(debug_assertions, target_os = "windows"))]
    manual: Option<Instant>,
    previous_start: Option<Instant>,
    start: Option<Instant>,
    interval: Option<Duration>,
    committed_before: u64,
    timeline_before: u32,
    real_before: Duration,
    real_after: Duration,
    overstep_before: Duration,
    overstep_after: Duration,
    #[cfg(debug_assertions)]
    probes_before: ProbePair,
    #[cfg(debug_assertions)]
    probes_after: ProbePair,
}

impl Run {
    // Select only in a separately designated developer validation runner.
    #[cfg(all(debug_assertions, target_os = "windows"))]
    pub(super) fn h11(open_seconds: u32) -> Self {
        assert!(open_seconds > 0, "H11 requires a positive whole second");
        Self {
            plan: Some(h11::Plan::Waiting(Duration::from_secs(open_seconds.into()))),
            ..Self::default()
        }
    }

    #[cfg(all(debug_assertions, target_os = "windows"))]
    fn restore_h11(&self, app: &mut App) {
        use bevy::time::TimeUpdateStrategy;
        if let Some(expected) = self.manual {
            assert!(matches!(
                app.world().resource::<TimeUpdateStrategy>(),
                TimeUpdateStrategy::ManualInstant(actual) if *actual == expected
            ));
            app.insert_resource(TimeUpdateStrategy::Automatic);
        }
    }

    pub(super) fn begin(&mut self, app: &mut App, start: Instant) {
        self.interval = self
            .previous_start
            .replace(start)
            .and_then(|previous| start.checked_duration_since(previous));
        self.start = Some(start);
        self.committed_before = app.world().resource::<Tick>().committed();
        self.timeline_before = app.world().resource::<LocalTimeline>().tick().0;
        self.real_before = app.world().resource::<Time<Real>>().elapsed();
        self.overstep_before = app.world().resource::<Time<Fixed>>().overstep();
        #[cfg(debug_assertions)]
        {
            self.probes_before = probe_pair(app.world());
        }
        #[cfg(all(debug_assertions, target_os = "windows"))]
        {
            self.hold = None;
            self.manual = None;
            if let Some((at, hold)) = self.plan.as_mut().and_then(|plan| plan.prepare(app)) {
                app.insert_resource(bevy::time::TimeUpdateStrategy::ManualInstant(at));
                self.manual = Some(at);
                self.hold = hold;
            }
        }
        app.world_mut().resource_mut::<DriverWitness>().0 = None;
        *app.world_mut().resource_mut::<Boundaries>() = Boundaries {
            start: Some(start),
            ..Boundaries::default()
        };
    }

    pub(super) fn observe_return(&mut self, world: &World) {
        self.real_after = world.resource::<Time<Real>>().elapsed();
        self.overstep_after = world.resource::<Time<Fixed>>().overstep();
        #[cfg(debug_assertions)]
        {
            self.probes_after = probe_pair(world);
        }
    }

    pub(super) fn finish(&self, app: &mut App, end: Instant, sleep: Option<(Duration, Duration)>) {
        #[cfg(all(debug_assertions, target_os = "windows"))]
        self.restore_h11(app);
        let start = self.start.expect("timed update must have a start");
        let world = app.world_mut();
        let boundaries = world.resource::<Boundaries>();
        let committed_after = world.resource::<Tick>().committed();
        let due = committed_after + world.resource::<Tick>().outstanding();
        let offset = |boundary: Option<Instant>| {
            boundary
                .and_then(|time| time.checked_duration_since(start))
                .map(|duration| duration.as_nanos())
        };
        let mut update = Update {
            start_ns: None,
            start_interval_ns: self.interval.map(|duration| duration.as_nanos()),
            receive_end_offset_ns: offset(boundaries.receive_end),
            fixed_before_offset_ns: offset(boundaries.fixed_before),
            fixed_after_offset_ns: offset(boundaries.fixed_after),
            send_end_offset_ns: offset(boundaries.send_end),
            update_end_offset_ns: end.duration_since(start).as_nanos(),
            sleep_requested_ns: sleep.map(|(requested, _)| requested.as_nanos()),
            sleep_actual_ns: sleep.map(|(_, actual)| actual.as_nanos()),
            due,
            committed_before: self.committed_before,
            committed_after,
            timeline_before: self.timeline_before,
            timeline_after: world.resource::<LocalTimeline>().tick().0,
            fixed_started: boundaries.fixed_started,
            fixed_finished: boundaries.fixed_finished,
            fixed_phases: boundaries.fixed_phases
                [..boundaries.fixed_started.min(FIXED_SAMPLE_CAPACITY)]
                .to_vec()
                .into_boxed_slice(),
            real_before_ns: self.real_before.as_nanos(),
            real_after_ns: self.real_after.as_nanos(),
            overstep_before_ns: self.overstep_before.as_nanos(),
            overstep_after_ns: self.overstep_after.as_nanos(),
            driver: world.resource::<DriverWitness>().0,
            #[cfg(debug_assertions)]
            probes: Box::new(UpdateProbes {
                armed: world
                    .get_resource::<SolverProbe>()
                    .is_some_and(|probe| probe.0.is_some()),
                #[cfg(target_os = "windows")]
                h11_qpc: self.hold.and_then(|h| h.qpc),
                #[cfg(target_os = "windows")]
                h11_hold_ns: self.hold.map(|hold| {
                    let sink = world.resource::<Sink>();
                    [hold.anchor, hold.began, hold.resumed]
                        .map(|at| sink.elapsed_ns(at).expect("H11 outside capture clock"))
                }),
                before: self.probes_before,
                after: self.probes_after,
            }),
        };
        let mut sink = world.resource_mut::<Sink>();
        update.start_ns = sink.elapsed_ns(start);
        sink.record_update(update);
    }
}

#[cfg(all(test, debug_assertions))]
mod tests {
    use super::*;
    use crate::server::sessions::SessionState;
    use bevy::time::TimeUpdateStrategy;

    #[cfg(target_os = "windows")]
    #[test]
    #[should_panic(expected = "H11 requires a positive whole second")]
    fn rejects_origin_without_a_committed_tick() {
        let _ = Run::h11(0);
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn real_hold_preserves_new_arrivals_and_both_solves() {
        let mut app = server_app();
        app.add_message::<WorkerResult>().configure_sets(
            FixedUpdate,
            Exchange.after(Phase::Prepare).before(Phase::Decide),
        );
        install(&mut app);
        app.finish();
        app.cleanup();
        let mut run = Run::h11(1);
        app.update();
        app.world_mut()
            .resource_mut::<NextState<SessionState>>()
            .set(SessionState::Open);
        let mut held = false;
        let mut previous_due = 0;
        let mut entered = false;
        let deadline = Instant::now() + Duration::from_secs(10);
        loop {
            assert!(Instant::now() < deadline, "fixture did not drain");
            run.begin(&mut app, Instant::now());
            app.update();
            run.observe_return(app.world());
            run.restore_h11(&mut app);
            let world = app.world();
            let tick = world.resource::<Tick>();
            let d = world.resource::<DriverWitness>().0.unwrap();
            let due = tick.committed() + tick.outstanding();
            let elapsed = d.sampled_elapsed.unwrap() - d.origin.unwrap();
            assert_eq!(u128::from(due), elapsed.as_nanos() * 60 / 1_000_000_000);
            let count = tick.committed() - run.committed_before;
            assert_eq!(count, (due - run.committed_before).min(8));
            let b = world.resource::<Boundaries>();
            assert_eq!(b.fixed_started, count as usize);
            assert_eq!(b.fixed_finished, count as usize);
            assert_eq!(
                world
                    .resource::<LocalTimeline>()
                    .tick()
                    .0
                    .wrapping_sub(run.timeline_before),
                count as u32
            );
            for (index, step) in b.fixed_phases[..count as usize].iter().enumerate() {
                assert_eq!(step.tick, Some(run.committed_before + index as u64 + 1));
                for (first, last) in [
                    (step.probes.before_2d, step.probes.after_2d),
                    (step.probes.before_3d, step.probes.after_3d),
                ] {
                    let before = first.unwrap().sample;
                    let after = last.unwrap().sample;
                    assert_eq!(after.last_reported_substeps, 1);
                    assert!((after.x_metres - before.x_metres - 0.010).abs() <= 0.001);
                }
            }
            if let Some(h) = run.hold {
                assert!(!held);
                assert!(h.resumed.duration_since(h.began) >= Duration::from_secs(1));
                assert_eq!(
                    world.resource::<Time<Real>>().last_update(),
                    Some(h.anchor + Duration::from_secs(1))
                );
                assert_eq!(
                    (previous_due, due, count, tick.outstanding()),
                    (60, 120, 8, 52)
                );
                held = true;
                // Local control only: guarantee a new arrival during repayment.
                std::thread::sleep(Duration::from_millis(20));
            } else if held {
                assert!(matches!(
                    world.resource::<TimeUpdateStrategy>(),
                    TimeUpdateStrategy::Automatic
                ));
                if !entered {
                    assert!(due > 120);
                    entered = true;
                }
                if tick.outstanding() == 0 {
                    break;
                }
            }
            previous_due = due;
            std::thread::sleep(Duration::from_millis(2));
        }
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn stalled_tick_recorder_preserves_committed_lane_and_solves() {
        use crate::shared::diagnostics::tests::{check_pressure_capture, start_stalled_writer};

        let baseline = run_pressure_lane(None, || {});
        // Timeout is a deadlock guard for the writer. Channels prove parking and release.
        let (recorder, resume, read) = start_stalled_writer(Duration::from_secs(60));
        assert_eq!(run_pressure_lane(Some(recorder), resume), baseline);
        let output = read();
        check_pressure_capture(&output, true).unwrap();
        assert_pressure_capture_refusals(&output);
    }

    #[cfg(target_os = "windows")]
    fn assert_pressure_capture_refusals(output: &str) {
        use crate::shared::diagnostics::tests::check_pressure_capture;

        let original: Vec<_> = output.lines().collect();
        for (index, field, replacement, error) in [
            (
                0,
                r#""role":"authority""#,
                r#""role":"client""#,
                "authority identity",
            ),
            (0, r#""runId":11"#, r#""runId":12"#, "authority identity"),
            (
                0,
                r#""sessionId":22"#,
                r#""sessionId":23"#,
                "authority identity",
            ),
            (
                0,
                r#""process":31"#,
                r#""process":32"#,
                "authority identity",
            ),
            (2, r#""kind":"tick""#, r#""kind":"link""#, "neutral tick"),
            (2, r#""tick":2,"#, r#""tick":3,"#, "neutral tick"),
            (4091, r#""tick":4091,"#, r#""tick":4092,"#, "effect tick"),
            (
                4092,
                r#""phase":"effectCommitted""#,
                r#""phase":"workerReply""#,
                "effect link",
            ),
            (4092, r#""tick":4091,"#, r#""tick":4092,"#, "effect link"),
            (
                4092,
                r#""requestId":4091,"#,
                r#""requestId":4092,"#,
                "effect link",
            ),
            (4098, r#""tick":4096,"#, r#""tick":4095,"#, "recovery tick"),
            (
                4098,
                r#""sequence":4101,"#,
                r#""sequence":4100,"#,
                "recovery tick",
            ),
        ] {
            let mut rows = original.clone();
            assert!(rows[index].contains(field));
            let changed = rows[index].replacen(field, replacement, 1);
            rows[index] = &changed;
            assert_eq!(check_pressure_capture(&rows.join("\n"), true), Err(error));
        }
        let mut swapped = original;
        swapped.swap(4091, 4092);
        assert_eq!(
            check_pressure_capture(&swapped.join("\n"), true),
            Err("effect tick")
        );
    }
    #[cfg(target_os = "windows")]
    #[derive(Debug, PartialEq)]
    struct PressureCommit {
        tick: u64,
        before_x: i32,
        after_x: i32,
        contact: (bool, bool, bool),
        probes: [(f32, f32); 2],
    }

    #[cfg(target_os = "windows")]
    fn run_pressure_lane(
        recorder: Option<crate::shared::diagnostics::Recorder>,
        resume: impl FnOnce(),
    ) -> Vec<PressureCommit> {
        use crate::server::simulation::{AcceptedMotion, Direction, MotionOutcome, Trace};
        use crate::shared::diagnostics::Recorder;
        use crate::shared::physics::lane::Lane;

        let mut app = server_app();
        app.add_message::<WorkerResult>()
            .configure_sets(
                FixedUpdate,
                Exchange.after(Phase::Prepare).before(Phase::Decide),
            )
            .add_systems(
                FixedUpdate,
                (|tick: Res<Tick>, mut motion: MessageWriter<AcceptedMotion>| {
                    if (4091..=4095).contains(&tick.current()) {
                        motion.write(AcceptedMotion {
                            tick: tick.current(),
                            request_id: tick.current(),
                            direction: Direction::Right,
                            source: None,
                        });
                    }
                })
                .in_set(Phase::Decide),
            );
        install(&mut app);
        let recording = recorder.is_some();
        if let Some(recorder) = recorder {
            app.insert_resource(recorder);
        }
        app.finish();
        app.cleanup();
        let mut run = Run::default();
        timed_update(&mut app, &mut run, Duration::ZERO, 0);
        app.world_mut()
            .resource_mut::<NextState<SessionState>>()
            .set(SessionState::Open);
        timed_update(&mut app, &mut run, Duration::ZERO, 0);
        let timeline_origin = app.world().resource::<LocalTimeline>().tick().0;

        let mut observed = Vec::with_capacity(4096);
        let mut previous_elapsed = 0;
        let mut previous_tick = 0;
        let mut previous_probes = [0.0; 2];
        let mut resume = Some(resume);
        for due in (8..=4088).step_by(8).chain(4089..=4096) {
            if due == 4096 {
                resume.take().unwrap()();
            }
            // First real nanosecond that owes this exact tick at 60 Hz.
            let elapsed = (due * 1_000_000_000_u64).div_ceil(60);
            let visits = (due - previous_tick) as usize;
            timed_update(
                &mut app,
                &mut run,
                Duration::from_nanos(elapsed - previous_elapsed),
                visits,
            );
            let world = app.world();
            let tick = world.resource::<Tick>();
            let witness = world.resource::<DriverWitness>().0.unwrap();
            assert_eq!(
                witness.sampled_elapsed.unwrap() - witness.origin.unwrap(),
                Duration::from_nanos(elapsed)
            );
            assert_eq!(witness.admitted_visits as usize, visits);
            assert_eq!(tick.committed(), due);
            assert_eq!(tick.outstanding(), 0);
            assert_eq!(
                world
                    .resource::<LocalTimeline>()
                    .tick()
                    .0
                    .wrapping_sub(timeline_origin),
                due as u32
            );
            assert_eq!(
                world.resource::<Time<Fixed>>().overstep(),
                Duration::from_nanos((elapsed * 60 % 1_000_000_000) / 60)
            );
            let trace = world.resource::<Trace>();
            assert_eq!(trace.dropped(), 0);
            assert_eq!(trace.records().len(), due as usize);

            let phases = &world.resource::<Boundaries>().fixed_phases[..visits];
            for (index, phase) in phases.iter().enumerate() {
                let number = previous_tick + index as u64 + 1;
                let row = &trace.records()[number as usize - 1];
                assert_eq!(phase.tick, Some(number));
                assert_eq!(row.tick, number);
                assert_eq!((row.scheduled, row.debt), (due, due - number));
                let x = |t: u64| -100 + 10 * t.saturating_sub(4090).min(5) as i32;
                let moving = (4091..=4095).contains(&number);
                assert_eq!(
                    (row.before_x_mm, row.after_x_mm),
                    (x(number - 1), x(number))
                );
                assert_eq!(row.request_id, moving.then_some(number));
                assert_eq!(row.committed_direction, moving.then_some(1));
                assert_eq!(
                    row.motion,
                    if moving {
                        MotionOutcome::Queued
                    } else {
                        MotionOutcome::NoAcceptedReply
                    }
                );
                let contact = (row.began, row.ended, row.overlapping);
                assert_eq!(contact, (number == 4094, false, number >= 4094));

                let mut probes = [(0.0, 0.0); 2];
                for (dimension, (before, after)) in [
                    (phase.probes.before_2d, phase.probes.after_2d),
                    (phase.probes.before_3d, phase.probes.after_3d),
                ]
                .into_iter()
                .enumerate()
                {
                    let (before, after) = (before.unwrap().sample, after.unwrap().sample);
                    same_body(before, after);
                    assert_eq!(before.x_metres, previous_probes[dimension]);
                    assert_eq!(after.last_reported_substeps, 1);
                    assert!((after.x_metres - before.x_metres - 0.010).abs() <= 0.001);
                    probes[dimension] = (before.x_metres, after.x_metres);
                    previous_probes[dimension] = after.x_metres;
                }
                observed.push(PressureCommit {
                    tick: number,
                    before_x: row.before_x_mm,
                    after_x: row.after_x_mm,
                    contact,
                    probes,
                });
            }
            assert_eq!(
                world.resource::<Lane>().x_mm(),
                observed.last().unwrap().after_x
            );
            previous_tick = due;
            previous_elapsed = elapsed;
        }
        if recording {
            app.world_mut()
                .remove_resource::<Recorder>()
                .unwrap()
                .finish()
                .unwrap();
        }
        observed
    }

    fn server_app() -> App {
        crate::server::app(crate::runtime::addon_host::Selection {
            experience: "movement".into(),
            mode: Some("movement".into()),
            client: Vec::new(),
            server: Vec::new(),
        })
    }

    fn timed_update(app: &mut App, run: &mut Run, elapsed: Duration, expected_visits: usize) {
        app.insert_resource(TimeUpdateStrategy::ManualDuration(elapsed));
        run.begin(app, Instant::now());
        app.update();
        run.observe_return(app.world());
        let boundaries = app.world().resource::<Boundaries>();
        assert_eq!(boundaries.fixed_started, expected_visits);
        assert_eq!(boundaries.fixed_finished, expected_visits);
    }

    fn same_body(before: ProbeValue, after: ProbeValue) {
        assert_eq!(before.context_entity, after.context_entity);
        assert_eq!(before.probe_entity, after.probe_entity);
        assert_eq!(before.body_handle, after.body_handle);
    }

    fn same_pose(before: ProbeValue, after: ProbeValue) {
        same_body(before, after);
        assert_eq!(before.x_metres, after.x_metres);
    }

    #[test]
    fn startup_probe_captures_zero_fence_and_first_solve() {
        let mut unarmed = server_app();
        unarmed.finish();
        unarmed.cleanup();
        unarmed.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO));
        unarmed.update();
        assert!(!unarmed.world().contains_resource::<SolverProbe>());
        let absent = probe_pair(unarmed.world());
        assert!(absent.two_d.is_none() && absent.three_d.is_none());
        crate::server::simulation::solve_probe::assert_unarmed_probe_absent(unarmed.world_mut());

        let mut app = server_app();
        // This fixture installs the ordinary observer. The worker and publisher
        // are outside this probe test, but the empty exchange stream is required.
        app.add_message::<WorkerResult>().configure_sets(
            FixedUpdate,
            Exchange.after(Phase::Prepare).before(Phase::Decide),
        );
        install(&mut app);
        app.finish();
        app.cleanup();

        let mut run = Run::default();
        timed_update(&mut app, &mut run, Duration::ZERO, 0);
        let startup_two = run
            .probes_after
            .two_d
            .expect("2D probe initialized at startup");
        let startup_three = run
            .probes_after
            .three_d
            .expect("3D probe initialized at startup");
        assert_ne!(startup_two.probe_entity, startup_three.probe_entity);
        assert_eq!((startup_two.x_metres, startup_three.x_metres), (0.0, 0.0));
        assert_eq!(
            (
                startup_two.last_reported_substeps,
                startup_three.last_reported_substeps
            ),
            (0, 0)
        );
        let timeline = app.world().resource::<LocalTimeline>().tick().0;

        app.world_mut()
            .resource_mut::<NextState<SessionState>>()
            .set(SessionState::Open);
        timed_update(&mut app, &mut run, Duration::ZERO, 0);
        let opened = app.world().resource::<DriverWitness>().0.unwrap();
        assert_eq!(opened.phase, SessionState::Open);
        assert_eq!(opened.admitted_visits, 0);
        let origin = opened.origin.expect("first Open clock origin");
        assert_eq!(opened.sampled_elapsed, Some(origin));
        assert_eq!(app.world().resource::<Tick>().committed(), 0);

        timed_update(&mut app, &mut run, Duration::from_millis(7), 0);
        let first_fence = app.world().resource::<DriverWitness>().0.unwrap();
        assert_eq!(first_fence.phase, SessionState::Open);
        assert_eq!(first_fence.origin, Some(origin));
        assert_eq!(
            first_fence.sampled_elapsed,
            Some(origin + Duration::from_millis(7))
        );
        assert_eq!(first_fence.admitted_visits, 0);
        assert_eq!(app.world().resource::<Tick>().committed(), 0);
        assert_eq!(app.world().resource::<LocalTimeline>().tick().0, timeline);
        for (initial, before, after) in [
            (
                startup_two,
                run.probes_before.two_d.unwrap(),
                run.probes_after.two_d.unwrap(),
            ),
            (
                startup_three,
                run.probes_before.three_d.unwrap(),
                run.probes_after.three_d.unwrap(),
            ),
        ] {
            same_pose(initial, before);
            same_pose(before, after);
            assert_eq!(after.last_reported_substeps, 0);
        }

        timed_update(&mut app, &mut run, Duration::from_nanos(9_666_667), 1);
        assert_eq!(app.world().resource::<Tick>().committed(), 1);
        let visit = app.world().resource::<Boundaries>().fixed_phases[0];
        assert_eq!(visit.tick, Some(1));
        assert_eq!(visit.timeline_tick, Some(timeline.wrapping_add(1)));
        let b2 = visit.probes.before_2d.unwrap();
        let a2 = visit.probes.after_2d.unwrap();
        let b3 = visit.probes.before_3d.unwrap();
        let a3 = visit.probes.after_3d.unwrap();
        let ordered = [b2, a2, b3, a3].map(|point| point.offset_ns.unwrap());
        assert!(ordered.windows(2).all(|pair| pair[0] <= pair[1]));
        for (before_update, before, after, after_update) in [
            (
                run.probes_before.two_d.unwrap(),
                b2.sample,
                a2.sample,
                run.probes_after.two_d.unwrap(),
            ),
            (
                run.probes_before.three_d.unwrap(),
                b3.sample,
                a3.sample,
                run.probes_after.three_d.unwrap(),
            ),
        ] {
            same_pose(before_update, before);
            same_body(before, after);
            assert!((after.x_metres - before.x_metres - 0.010).abs() <= 0.001);
            assert_eq!(after.last_reported_substeps, 1);
            same_pose(after, after_update);
        }
    }
}

// A designated validation run uses real, already elapsed Instants. No route,
// feature or environment variable selects this in the ordinary runner.
#[cfg(all(debug_assertions, target_os = "windows"))]
mod h11 {
    use super::*;
    use crate::server::sessions::SessionState;
    use bevy::time::TimeUpdateStrategy;

    const SECOND: Duration = Duration::from_secs(1);

    #[derive(Clone, Copy)]
    pub(super) struct Hold {
        pub(super) anchor: Instant,
        pub(super) qpc: Option<[i64; 2]>,
        pub(super) began: Instant,
        pub(super) resumed: Instant,
    }

    #[derive(Clone, Copy)]
    pub(super) enum Plan {
        Waiting(Duration),
        Aligned(Instant),
        Spent,
    }

    impl Plan {
        pub(super) fn prepare(&mut self, app: &mut App) -> Option<(Instant, Option<Hold>)> {
            if matches!(self, Self::Spent) {
                return None;
            }
            let world = app.world();
            let Some(d) = world.resource::<DriverWitness>().0 else {
                return None;
            };
            if d.phase != SessionState::Open {
                return None;
            }
            assert_eq!(d.paused, Some(false));
            assert_eq!(d.paused_elapsed, Some(Duration::ZERO));
            let real = world.resource::<Time<Real>>();
            let last = real.last_update().expect("H11 missing real instant");
            assert_eq!(d.sampled_elapsed, Some(real.elapsed()));
            let active = real.elapsed() - d.origin.expect("H11 missing origin");
            assert!(matches!(
                world.resource::<TimeUpdateStrategy>(),
                TimeUpdateStrategy::Automatic
            ));
            match *self {
                Self::Waiting(offset) => {
                    assert!(active < offset, "H11 missed designated fence");
                    let fence = last + (offset - active);
                    let now = Instant::now();
                    // Select only elapsed instants. Split at the requested fence.
                    if now >= fence {
                        *self = Self::Aligned(fence);
                    }
                    Some((now.min(fence), None))
                }
                Self::Aligned(anchor) => {
                    assert_eq!(anchor, last);
                    let tick = world.resource::<Tick>();
                    assert_eq!(tick.outstanding(), 0, "H11 start has debt");
                    assert_eq!(
                        active.as_nanos() * 60,
                        u128::from(tick.committed()) * 1_000_000_000
                    );
                    assert_eq!(world.resource::<Time<Fixed>>().overstep(), Duration::ZERO);
                    *self = Self::Spent;
                    let began = Instant::now();
                    let first = crate::shared::diagnostics::h11_qpc();
                    std::thread::sleep(SECOND);
                    let last = crate::shared::diagnostics::h11_qpc();
                    let resumed = Instant::now();
                    assert!(resumed.duration_since(began) >= SECOND);
                    // The next automatic sample includes all overshoot and work.
                    Some((
                        anchor + SECOND,
                        Some(Hold {
                            qpc: first.zip(last).map(|(a, b)| [a, b]),
                            anchor,
                            began,
                            resumed,
                        }),
                    ))
                }
                Self::Spent => unreachable!(),
            }
        }
    }
}
