use super::NetworkSet;
use bevy::prelude::*;

pub(super) fn install(app: &mut App) {
    #[cfg(feature = "server")]
    app.add_systems(PostUpdate, server::publish.in_set(NetworkSet::Send));
    #[cfg(feature = "client")]
    app.add_systems(PreUpdate, client::observe.in_set(NetworkSet::Receive));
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
    use bevy::prelude::*;
    use lightyear::prelude::{Connected, MessageReceiver, Remote, client::NetcodeClient};
    use std::collections::VecDeque;

    #[derive(Default)]
    pub(super) struct Stream {
        link: Option<Entity>,
        pending: VecDeque<UpdateRecord>,
        last_cue: u64,
        failed: bool,
    }

    pub(super) fn observe(
        mut links: Query<
            (Entity, &mut MessageReceiver<UpdateRecord>),
            (With<Connected>, With<NetcodeClient>),
        >,
        baselines: Query<(&Baseline, &ConfirmedState), With<Remote>>,
        mut stream: Local<Stream>,
        mut last: ResMut<LastConfirmed>,
        mut observations: MessageWriter<Observation>,
        mut outcomes: MessageWriter<InputOutcome>,
        mut cues: MessageWriter<ContactCue>,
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
        let checkpoint = baselines.single().ok();
        if last.0.is_none()
            && let Some((base, _)) = checkpoint
        {
            let observation = Observation {
                epoch: base.epoch,
                state: base.state,
                baseline: true,
            };
            stream.last_cue = base.state.tick;
            observations.write(observation);
            last.0 = Some(observation);
        }
        // Replicon and the ordered channel can arrive in either order.
        // Never invent a join point or consume a partial journal.
        for record in receiver.receive() {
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
        }
        let (Some(mut current), Some((base, confirmed))) = (last.0, checkpoint) else {
            return;
        };
        if base.epoch != current.epoch {
            return;
        }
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
                    return;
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
                    observations.write(current);
                    last.0 = Some(current);
                }
                UpdateRecord::Outcome(reply) if reply.epoch == current.epoch => {
                    outcomes.write(reply);
                }
                UpdateRecord::Cue(cue)
                    if cue.epoch == current.epoch
                        && cue.tick > stream.last_cue
                        && cue.tick <= current.state.tick =>
                {
                    stream.last_cue = cue.tick;
                    cues.write(cue);
                }
                _ => {}
            }
        }
    }
}
