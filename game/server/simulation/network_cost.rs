//! Receive and send time in a tick's critical work.
//!
//! Critical work of tick T is its `begin_tick` to `record_tick` span, plus the
//! receive and send brackets of every update after the last update that ran a
//! tick, through the update that runs T. Catch-up ticks in one update each carry
//! the whole amount. Over-counting there is accepted, under-counting is not.
//! Not included: pacing sleep, and First, Last, journaling and idle polling.
//! Idle updates repeat as often as the pacing allows, so their fixed cost is not
//! work a tick requires. Tick debt and the tick interval still show any delay
//! they cause.

use std::time::{Duration, Instant};

use bevy::{
    app::{RunFixedMainLoopSystems, SpawnScene},
    prelude::*,
};
use lightyear::prelude::LinkSystems;

use crate::shared::diagnostics::{Metric, Recorder, Sample};

/// Tick samples held until the send of their update has finished. Each keeps
/// the stamp of the moment it happened. The capture reader requires rows in
/// time order, so every sample a tick produces is held here, in order.
#[derive(Resource, Default)]
pub(in crate::server) struct PendingTicks {
    network: Duration,
    receive_started: Option<Instant>,
    send_started: Option<Instant>,
    samples: Vec<(Duration, Sample)>,
}

impl PendingTicks {
    /// `stamp` is `Recorder::elapsed` at the time of the event.
    pub(in crate::server) fn hold(&mut self, stamp: Duration, sample: Sample) {
        self.samples.push((stamp, sample));
    }
}

pub(super) fn register(app: &mut App) {
    app.init_resource::<PendingTicks>()
        // The inner marks are schedule boundaries, so no network system in
        // PreUpdate or PostUpdate can fall outside them by ordering.
        .add_systems(PreUpdate, start_receive.before(LinkSystems::Receive))
        .add_systems(
            RunFixedMainLoop,
            finish_receive.in_set(RunFixedMainLoopSystems::BeforeFixedMainLoop),
        )
        .add_systems(SpawnScene, start_send)
        .add_systems(PostUpdate, finish_send.after(LinkSystems::Send));
}

fn start_receive(mut pending: ResMut<PendingTicks>) {
    pending.receive_started = Some(Instant::now());
}

fn finish_receive(mut pending: ResMut<PendingTicks>) {
    if let Some(started) = pending.receive_started.take() {
        pending.network += started.elapsed();
    }
}

fn start_send(mut pending: ResMut<PendingTicks>) {
    pending.send_started = Some(Instant::now());
}

// A lost sample is counted by the recorder. It is never written as zero.
fn finish_send(mut pending: ResMut<PendingTicks>, recorder: Option<ResMut<Recorder>>) {
    if let Some(started) = pending.send_started.take() {
        pending.network += started.elapsed();
    }
    if pending.samples.is_empty() {
        return;
    }
    // Only a tick takes the network time. Links alone leave it for the next one.
    let ticked = pending
        .samples
        .iter()
        .any(|(_, sample)| matches!(sample, Sample::Tick(_)));
    let network = if ticked {
        std::mem::take(&mut pending.network)
    } else {
        Duration::ZERO
    };
    let Some(mut recorder) = recorder else {
        pending.samples.clear();
        return;
    };
    for (stamp, mut sample) in pending.samples.drain(..) {
        if let Sample::Tick(tick) = &mut sample
            && let Metric::Measured(work) = &mut tick.critical_work
        {
            *work += network;
        }
        recorder.record_at(sample, stamp);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::server::sessions::SessionState;
    use crate::server::simulation::RecordTick;
    use crate::shared::{
        diagnostics::{CaptureIdentity, Role},
        networking::{NetworkSet, TICK_DURATION},
    };
    use bevy::time::TimeUpdateStrategy;

    // Far above the fixed span of an empty tick.
    const SLOW: Duration = Duration::from_millis(300);

    #[derive(Resource, Default)]
    struct Delays {
        receive: Duration,
        send: Duration,
        after_receive: Duration,
        before_send: Duration,
        exit: bool,
    }

    fn slow_after_receive(delays: Res<Delays>) {
        std::thread::sleep(delays.after_receive);
    }

    fn slow_before_send(delays: Res<Delays>) {
        std::thread::sleep(delays.before_send);
    }

    fn slow_receive(delays: Res<Delays>) {
        std::thread::sleep(delays.receive);
    }

    fn slow_send(delays: Res<Delays>) {
        std::thread::sleep(delays.send);
    }

    fn request_exit(delays: Res<Delays>, mut exit: MessageWriter<AppExit>) {
        if delays.exit {
            exit.write(AppExit::Success);
        }
    }

    fn step(app: &mut App, elapsed: Duration) {
        app.insert_resource(TimeUpdateStrategy::ManualDuration(elapsed));
        app.update();
    }

    #[derive(Debug)]
    struct Row {
        tick: u64,
        stamp: Duration,
        work: Duration,
    }

    /// Recorder time just before and just after each `record_tick`.
    #[derive(Resource, Default)]
    struct Stamps {
        before: Vec<Duration>,
        after: Vec<Duration>,
    }

    fn stamp_before(recorder: Option<Res<Recorder>>, mut stamps: ResMut<Stamps>) {
        if let Some(recorder) = recorder {
            stamps.before.push(recorder.elapsed());
        }
    }

    fn stamp_after(recorder: Option<Res<Recorder>>, mut stamps: ResMut<Stamps>) {
        if let Some(recorder) = recorder {
            stamps.after.push(recorder.elapsed());
        }
    }

    /// Every tick row written while `drive` runs. Each row's stamp must be the
    /// time of its tick, not the time it was written.
    fn capture(name: &str, drive: impl FnOnce(&mut App)) -> Vec<Row> {
        let mut app = crate::server::app(crate::runtime::addon_host::Selection {
            experience: "movement".into(),
            mode: Some("movement".into()),
            client: Vec::new(),
            server: Vec::new(),
        });
        app.init_resource::<Delays>()
            .init_resource::<Stamps>()
            .add_systems(
                FixedPostUpdate,
                (
                    stamp_before.before(RecordTick),
                    stamp_after.after(RecordTick),
                ),
            )
            .add_systems(PreUpdate, slow_receive.in_set(LinkSystems::Receive))
            .add_systems(PostUpdate, slow_send.in_set(LinkSystems::Send))
            .add_systems(PreUpdate, slow_after_receive.after(NetworkSet::Receive))
            .add_systems(PostUpdate, slow_before_send.before(NetworkSet::Send))
            .add_systems(FixedUpdate, request_exit);
        app.finish();
        app.cleanup();
        step(&mut app, Duration::ZERO);
        app.world_mut()
            .resource_mut::<NextState<SessionState>>()
            .set(SessionState::Open);
        step(&mut app, Duration::ZERO);

        let path = std::env::temp_dir().join(format!(
            "wreckshop-network-cost-{name}-{}.jsonl",
            std::process::id()
        ));
        let identity = CaptureIdentity {
            run_id: 1,
            session_id: 1,
            process: 1,
            role: Role::Authority,
        };
        app.insert_resource(Recorder::open(&path, identity).unwrap());
        drive(&mut app);
        let stamps = app.world_mut().remove_resource::<Stamps>().unwrap();
        app.world_mut()
            .remove_resource::<Recorder>()
            .unwrap()
            .finish()
            .unwrap();
        let output = std::fs::read_to_string(&path).unwrap();
        std::fs::remove_file(&path).unwrap();
        let lines: Vec<serde_json::Value> = output
            .lines()
            .map(|line| serde_json::from_str(line).unwrap())
            .collect();
        // What the capture reader requires: no lost row, no clock going back.
        assert!(lines.iter().all(|line| line["kind"] != "gap"), "{output}");
        let times: Vec<u64> = lines.iter().filter_map(|line| line["elapsedNs"].as_u64()).collect();
        assert!(times.is_sorted(), "{output}");
        let rows: Vec<Row> = lines
            .iter()
            .filter(|row| row["kind"] == "tick")
            .map(|row| Row {
                tick: row["tick"].as_u64().unwrap(),
                stamp: Duration::from_nanos(row["elapsedNs"].as_u64().unwrap()),
                work: Duration::from_nanos(row["criticalWorkNs"]["value"].as_u64().unwrap()),
            })
            .collect();
        assert_eq!(rows.len(), stamps.after.len());
        for (index, row) in rows.iter().enumerate() {
            assert!(
                stamps.before[index] <= row.stamp && row.stamp <= stamps.after[index],
                "{row:?}"
            );
        }
        rows
    }

    include!("cases/network_cost/receive_without_a_tick_reaches_the_next_tick.rs");
    include!("cases/network_cost/send_time_is_critical_work.rs");
    include!("cases/network_cost/ticks_in_one_update_each_carry_receive_time.rs");
    include!("cases/network_cost/final_tick_is_written_with_its_send_time.rs");
    include!("cases/network_cost/replies_and_ticks_stay_in_time_order.rs");
    include!("cases/network_cost/work_after_receive_is_critical_work.rs");
    include!("cases/network_cost/work_before_send_is_critical_work.rs");
}
