use super::NetworkSet;
use bevy::prelude::*;

pub(super) fn install(app: &mut App) {
    #[cfg(feature = "server")]
    app.add_systems(PostUpdate, server::publish.in_set(NetworkSet::Send));
    #[cfg(feature = "client")]
    app.add_systems(PreUpdate, client::observe.in_set(NetworkSet::Receive));
    #[cfg(all(feature = "client", windows, debug_assertions))]
    client::history::install(app);
}

#[cfg(feature = "server")]
mod server {
    use crate::shared::networking::protocol::*;
    use bevy::prelude::*;
    use lightyear::prelude::{
        Connected, MessageSender, NetworkTarget, RemoteId, Replicate, ReplicationSender,
        server::ClientOf,
    };
    use std::collections::HashMap;

    pub(super) struct Stream {
        entity: Entity,
        epoch: u64,
        baseline_tick: u64,
        last_tick: u64,
        last_cue: u64,
    }

    pub(super) fn publish(
        mut commands: Commands,
        mut links: Query<
            (&Audience, &RemoteId, &mut MessageSender<UpdateRecord>),
            (With<ClientOf>, With<Connected>),
        >,
        mut streams: Local<HashMap<Entity, Stream>>,
        mut states: MessageReader<PublishState>,
        mut outcomes: MessageReader<PublishOutcome>,
        mut cues: MessageReader<PublishCue>,
    ) {
        streams.retain(|peer, stream| {
            if links
                .get(*peer)
                .is_ok_and(|(a, _, _)| a.epoch == stream.epoch)
            {
                return true;
            }
            commands.entity(stream.entity).despawn();
            if let Ok(mut old) = commands.get_entity(*peer) {
                old.remove::<ReplicationSender>();
            }
            false
        });
        for &PublishState { peer, epoch, state } in states.read() {
            let Ok((audience, remote, mut sender)) = links.get_mut(peer) else {
                continue;
            };
            if epoch != audience.epoch {
                continue;
            }
            if let Some(stream) = streams.get_mut(&peer) {
                if state.tick > stream.last_tick {
                    commands.entity(stream.entity).insert(state);
                    sender.send::<Updates>(UpdateRecord::State { epoch, state });
                    stream.last_tick = state.tick;
                }
            } else {
                commands.entity(peer).insert(ReplicationSender);
                let entity = commands
                    .spawn((
                        Baseline { epoch, state },
                        state,
                        Replicate::to_clients(NetworkTarget::Single(remote.0)),
                    ))
                    .id();
                streams.insert(
                    peer,
                    Stream {
                        entity,
                        epoch,
                        baseline_tick: state.tick,
                        last_tick: state.tick,
                        last_cue: state.tick,
                    },
                );
            }
        }
        for PublishOutcome { peer, outcome } in outcomes.read() {
            if let Ok((a, _, mut sender)) = links.get_mut(*peer)
                && a.epoch == outcome.epoch
            {
                sender.send::<Updates>(UpdateRecord::Outcome(outcome.clone()));
            }
        }
        // The single lane has at most one sensor entry per committed tick.
        for &PublishCue { peer, cue } in cues.read() {
            if let Some(stream) = streams.get_mut(&peer)
                && stream.epoch == cue.epoch
                && cue.tick > stream.baseline_tick
                && cue.tick > stream.last_cue
                && cue.tick <= stream.last_tick
                && let Ok((_, _, mut sender)) = links.get_mut(peer)
            {
                sender.send::<Updates>(UpdateRecord::Cue(cue));
                stream.last_cue = cue.tick;
            }
        }
    }
}

#[cfg(feature = "client")]
mod client {
    use crate::shared::networking::protocol::*;
    use bevy::{ecs::system::SystemParam, prelude::*};
    use lightyear::prelude::{Connected, MessageReceiver, Remote, client::NetcodeClient};
    use std::collections::VecDeque;

    #[cfg(all(windows, debug_assertions))]
    pub(super) mod history {
        use super::*;
        use bevy::diagnostic::{FrameCount, update_frame_count};
        use std::{io::Write, time::Instant};

        pub(in super::super) fn install(app: &mut App) {
            // Same supervised EarlyMovement A selection as the frame probe.
            if std::env::var("WRECKSHOP_FRAME_CONTROL").as_deref() == Ok("1")
                && [
                    "WRECKSHOP_LIVE_TRACE",
                    "WRECKSHOP_CLIENT_CAPTURE",
                    "WRECKSHOP_FRAME_DIR",
                ]
                .iter()
                .all(|key| std::env::var_os(key).is_some_and(|path| !path.is_empty()))
            {
                app.insert_resource(History {
                    origin: Instant::now(),
                    current: None,
                    recent: VecDeque::with_capacity(8),
                })
                .add_systems(Last, finish.after(update_frame_count));
            }
        }

        #[derive(Resource)]
        pub(crate) struct History {
            origin: Instant,
            current: Option<Sample>,
            recent: VecDeque<(u32, Sample)>,
        }

        #[derive(Default)]
        struct Sample {
            entered_ns: u128,
            previous: Option<u64>,
            pending: usize,
            pending_head: Option<u64>,
            checkpoint: Option<u64>,
            first_record_ns: Option<u128>,
            dequeued: usize,
            new_states: Span,
            first_emit_ns: Option<u128>,
            emitted: Span,
            end_ns: Option<u128>,
        }

        #[derive(Default)]
        struct Span {
            first: Option<u64>,
            last: Option<u64>,
            count: usize,
        }

        impl Span {
            fn push(&mut self, tick: u64) {
                self.first.get_or_insert(tick);
                self.last = Some(tick);
                self.count += 1;
            }

            fn bounds(&self) -> (Option<u64>, Option<u64>, usize) {
                (self.first, self.last, self.count)
            }
        }

        impl History {
            pub(super) fn begin(&mut self, stream: &Stream, last: &LastConfirmed, tick: Option<u64>) {
                self.current = Some(Sample {
                    entered_ns: self.origin.elapsed().as_nanos(),
                    previous: last.0.map(|o| o.state.tick),
                    pending: stream.pending.len(),
                    pending_head: match stream.pending.front() {
                        Some(UpdateRecord::State { state, .. }) => Some(state.tick),
                        _ => None,
                    },
                    checkpoint: tick,
                    ..default()
                });
            }

            pub(super) fn dequeued(&mut self, record: &UpdateRecord) {
                let Some(row) = &mut self.current else {
                    return;
                };
                if row.dequeued == 0 {
                    row.first_record_ns = Some(self.origin.elapsed().as_nanos());
                }
                row.dequeued += 1;
                if let UpdateRecord::State { state, .. } = record {
                    row.new_states.push(state.tick);
                }
            }

            pub(super) fn emitted(&mut self, tick: u64) {
                if let Some(row) = &mut self.current {
                    if row.emitted.count == 0 {
                        row.first_emit_ns = Some(self.origin.elapsed().as_nanos());
                    }
                    row.emitted.push(tick);
                }
            }

            pub(super) fn end(&mut self) {
                if let Some(row) = &mut self.current {
                    row.end_ns = Some(self.origin.elapsed().as_nanos());
                }
            }
        }

        // Key the actual update after Bevy increments its counter, just like
        // publish_frame_control. No per-frame output or receipt dependency.
        fn finish(
            mut history: ResMut<History>,
            frame: Res<FrameCount>,
            mut exits: MessageReader<AppExit>,
        ) {
            if let Some(row) = history.current.take() {
                if history.recent.len() == 8 {
                    history.recent.pop_front();
                }
                history.recent.push_back((frame.0, row));
            }
            if exits.read().any(AppExit::is_error) {
                let mut output = std::io::stdout().lock();
                for (frame, row) in history.recent.drain(..) {
                    let _ = writeln!(
                        output,
                        "client_receive_window bevy_frame={frame} entered_ns={} previous={:?} pending={} pending_head_state={:?} checkpoint={:?} first_record_ns={:?} dequeued={} new_states={:?} first_emit_ns={:?} emitted={:?} end_ns={:?}",
                        row.entered_ns, row.previous, row.pending, row.pending_head, row.checkpoint,
                        row.first_record_ns, row.dequeued, row.new_states.bounds(), row.first_emit_ns,
                        row.emitted.bounds(), row.end_ns
                    );
                }
            }
        }
    }

    #[derive(Default)]
    pub(super) struct Stream {
        link: Option<Entity>,
        pending: VecDeque<UpdateRecord>,
        last_cue: u64,
        failed: bool,
    }

    /// Messages produced by one receive pass, plus its optional diagnostic window.
    #[derive(SystemParam)]
    pub(super) struct Delivery<'w> {
        observations: MessageWriter<'w, Observation>,
        outcomes: MessageWriter<'w, InputOutcome>,
        cues: MessageWriter<'w, ContactCue>,
        #[cfg(all(windows, debug_assertions))]
        history: Option<ResMut<'w, history::History>>,
    }

    pub(super) fn observe(
        mut links: Query<
            (Entity, &mut MessageReceiver<UpdateRecord>),
            (With<Connected>, With<NetcodeClient>),
        >,
        baselines: Query<(&Baseline, &ConfirmedState), With<Remote>>,
        mut stream: Local<Stream>,
        mut last: ResMut<LastConfirmed>,
        mut delivery: Delivery,
    ) {
        let Ok((peer, mut receiver)) = links.single_mut() else {
            *stream = Stream::default();
            last.0 = None;
            return;
        };
        if stream.link != Some(peer) {
            *stream = Stream {
                link: Some(peer),
                ..default()
            };
            last.0 = None;
        }
        if stream.failed {
            return;
        }
        consume(
            receiver.receive(),
            baselines.single().ok(),
            &mut stream,
            &mut last,
            &mut delivery,
        );
    }

    fn consume(
        records: impl Iterator<Item = UpdateRecord>,
        checkpoint: Option<(&Baseline, &ConfirmedState)>,
        stream: &mut Stream,
        last: &mut ResMut<LastConfirmed>,
        delivery: &mut Delivery,
    ) {
        #[cfg(all(windows, debug_assertions))]
        if let Some(history) = delivery.history.as_deref_mut() {
            history.begin(stream, last, checkpoint.map(|(_, state)| state.tick));
        }
        if last.0.is_none()
            && let Some((base, _)) = checkpoint
        {
            let observation = Observation {
                epoch: base.epoch,
                state: base.state,
                baseline: true,
            };
            stream.last_cue = base.state.tick;
            delivery.observations.write(observation);
            #[cfg(all(windows, debug_assertions))]
            if let Some(history) = delivery.history.as_deref_mut() {
                history.emitted(observation.state.tick);
            }
            last.0 = Some(observation);
        }
        // Replicon and the ordered channel can arrive in either order.
        // Never invent a join point or consume a partial journal.
        let confirmed = match (last.0, checkpoint) {
            (Some(current), Some((base, state))) if base.epoch == current.epoch => Some(state),
            _ => None,
        };
        // Records retained by an earlier pass may be confirmed by now.
        if let Some(confirmed) = confirmed
            && !drain(confirmed, stream, last, delivery)
        {
            return;
        }
        for record in records {
            #[cfg(all(windows, debug_assertions))]
            if let Some(history) = delivery.history.as_deref_mut() {
                history.dequeued(&record);
            }
            // Confirmed records have already left, so this bounds only the
            // records that still wait for a checkpoint.
            if stream.pending.len() == 256 {
                stream.failed = true;
                stream.pending.clear();
                last.0 = None;
                error!(
                    "Movement journal exceeded the confirmation buffer. Reconnect for a new baseline."
                );
                return;
            }
            stream.pending.push_back(record);
            if let Some(confirmed) = confirmed
                && !drain(confirmed, stream, last, delivery)
            {
                return;
            }
        }
        #[cfg(all(windows, debug_assertions))]
        if confirmed.is_some()
            && let Some(history) = delivery.history.as_deref_mut()
        {
            history.end();
        }
    }

    /// Deliver every pending record the checkpoint covers. Returns false once
    /// the stream has failed.
    fn drain(
        confirmed: &ConfirmedState,
        stream: &mut Stream,
        last: &mut ResMut<LastConfirmed>,
        delivery: &mut Delivery,
    ) -> bool {
        let Some(mut current) = last.0 else {
            return true;
        };
        // The replicated component is the watermark. Retain exact intermediate
        // samples when Replicon coalesces multiple updates into one checkpoint.
        while let Some(record) = stream.pending.front() {
            if let UpdateRecord::State { state, .. } = record {
                if state.tick > confirmed.tick {
                    break;
                }
                if state.tick == confirmed.tick && state != confirmed {
                    error!(
                        "Movement state mismatch at confirmed tick {}",
                        confirmed.tick
                    );
                    stream.failed = true;
                    last.0 = None;
                    return false;
                }
            }
            let Some(record) = stream.pending.pop_front() else {
                break;
            };
            match record {
                UpdateRecord::State { epoch, state }
                    if epoch == current.epoch
                        && state.body_id == current.state.body_id
                        && state.tick > current.state.tick =>
                {
                    current = Observation {
                        epoch,
                        state,
                        baseline: false,
                    };
                    delivery.observations.write(current);
                    #[cfg(all(windows, debug_assertions))]
                    if let Some(history) = delivery.history.as_deref_mut() {
                        history.emitted(current.state.tick);
                    }
                    last.0 = Some(current);
                }
                UpdateRecord::Outcome(reply) if reply.epoch == current.epoch => {
                    delivery.outcomes.write(reply);
                }
                UpdateRecord::Cue(cue)
                    if cue.epoch == current.epoch
                        && cue.tick > stream.last_cue
                        && cue.tick <= current.state.tick =>
                {
                    stream.last_cue = cue.tick;
                    delivery.cues.write(cue);
                }
                _ => {}
            }
        }
        true
    }

    #[cfg(test)]
    mod tests {
        use super::*;
        use bevy::ecs::system::SystemState;

        include!("cases/replication/confirmed_backlog_beyond_the_buffer_is_delivered.rs");
        include!("cases/replication/unconfirmed_backlog_beyond_the_buffer_fails_the_stream.rs");

        fn state(tick: u64) -> ConfirmedState {
            ConfirmedState {
                tick,
                body_id: 7,
                position_mm: [tick as i32, 0, 0],
                owner: Some(31),
                revision: 1,
                contacts: 0,
            }
        }

        /// Run receive passes from a baseline at tick 1. Each pass delivers
        /// states for its tick range, then sees its confirmed checkpoint.
        fn receive(passes: &[(std::ops::RangeInclusive<u64>, u64)]) -> (Stream, World) {
            let mut world = World::new();
            world.init_resource::<LastConfirmed>();
            world.init_resource::<Messages<Observation>>();
            world.init_resource::<Messages<InputOutcome>>();
            world.init_resource::<Messages<ContactCue>>();
            let mut stream = Stream::default();
            let baseline = Baseline {
                epoch: 4,
                state: state(1),
            };
            let mut system = SystemState::<(ResMut<LastConfirmed>, Delivery)>::new(&mut world);
            for (ticks, confirmed) in passes {
                let (mut last, mut delivery) = system.get_mut(&mut world).unwrap();
                consume(
                    ticks.clone().map(|tick| UpdateRecord::State {
                        epoch: 4,
                        state: state(tick),
                    }),
                    Some((&baseline, &state(*confirmed))),
                    &mut stream,
                    &mut last,
                    &mut delivery,
                );
            }
            (stream, world)
        }

        fn delivered(world: &World) -> Vec<u64> {
            world
                .resource::<Messages<Observation>>()
                .iter_current_update_messages()
                .map(|observation| observation.state.tick)
                .collect()
        }
    }
}
