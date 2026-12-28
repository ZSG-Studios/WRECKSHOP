//! Reviewed native adapters. No transport message or guest result is an effect.
use super::*;
use crate::server::{
    live::{
        AuthorityFact, LaneSample, PeerRetirement, PeerRetirementReason, PreparedExchange,
        Publication, ReviewedAuthorityEdges, WorkerResult, WorkerStatus,
        worker::{Outcome, Worker},
    },
    sessions::SessionState,
    simulation::{AcceptedMotion, Direction, Phase, Tick},
};
use crate::shared::{
    networking::{
        Audience, ConfirmedState, ContactCue, InputOutcome, NetworkSet, ProjectVersion, PublishCue,
        PublishOutcome, PublishState, ReceivedInput, ReceivedVersion,
    },
    physics::lane::Lane,
};
use lightyear::prelude::{
    Connected, Disconnect, PeerId, RemoteId,
    server::{ClientOf, TokenUserData},
};
use std::{collections::HashSet, time::Instant};

// One body in this explicitly selected Stage 1 session, never an engine pointer.
const BODY_ID: u64 = 1;
const ATTEMPTS: usize = 4096;
const CONTACTS: usize = 64;
const INPUTS_PER_TICK: usize = MAX_PEERS * QUEUE;

type Links<'w, 's> = Query<
    'w,
    's,
    (
        Entity,
        &'static RemoteId,
        &'static TokenUserData,
        &'static ProtocolApproval,
    ),
    (With<Connected>, With<ClientOf>),
>;

#[derive(Resource, Default)]
struct Edges {
    incarnation: Option<u64>,
    sample: Option<LaneSample>,
    attempted: HashSet<Entity>,
    // First published tick per attempt; no historical cue on join/rejoin.
    baselines: HashMap<Entity, u64>,
    prepared: Option<Prepared>,
    settled: Vec<Settled>,
    contacts: VecDeque<(u64, u64)>,
    next_contact: u64,
    cue: Option<(u64, u64)>,
    faulted: bool,
}

pub(super) fn install(app: &mut App) {
    app.init_resource::<Edges>()
        .add_systems(
            FixedUpdate,
            (
                collect.in_set(Phase::Collect),
                prepare.in_set(Phase::Prepare),
                decide.in_set(Phase::Decide),
                publish.in_set(Phase::Publish),
            )
                .run_if(in_state(SessionState::Open)),
        )
        .add_systems(PreUpdate, versions.after(NetworkSet::Receive))
        .add_systems(OnExit(SessionState::Open), retire)
        .insert_resource(ReviewedAuthorityEdges);
}

// Authenticate the actual Netcode identity before comparing the peer's claim.
fn versions(
    mut commands: Commands,
    links: Query<(&RemoteId, &TokenUserData), (With<Connected>, With<ClientOf>)>,
    expected: Res<ProjectVersion>,
    mut received: MessageReader<ReceivedVersion>,
    mut facts: MessageWriter<AuthorityFact>,
    mut authority: ResMut<Authority>,
    mut edges: ResMut<Edges>,
) {
    for claim in received.read().take(ATTEMPTS) {
        let Ok((remote, data)) = links.get(claim.peer) else {
            continue;
        };
        let PeerId::Netcode(attempt) = remote.0 else {
            continue;
        };
        let mut authentication = Admission::default();
        let approval = authentication
            .admit(attempt, &data.0)
            .map_err(|_| Refusal::Authentication)
            .and_then(|_| {
                if expected.schema != claim.schema {
                    return Err(Refusal::Authentication);
                }
                ProtocolApproval::compare(attempt, claim.schema, claim.digest, expected.digest)
            });
        match approval {
            Ok(approval)
                if !edges.attempted.contains(&claim.peer)
                    || authority.identity(claim.peer).is_some() =>
            {
                commands.entity(claim.peer).insert(approval);
            }
            _ => {
                if let Some(id) = authority.identity(claim.peer) {
                    authority.disconnect(claim.peer);
                    retirement(
                        &mut facts,
                        claim.peer,
                        id,
                        authority.tick,
                        PeerRetirementReason::Unknown,
                    );
                }
                edges.baselines.remove(&claim.peer);
                if edges.attempted.len() < ATTEMPTS {
                    edges.attempted.insert(claim.peer);
                }
                commands
                    .entity(claim.peer)
                    .remove::<(ProtocolApproval, Audience)>();
                commands.trigger(Disconnect { entity: claim.peer });
                eprintln!("movement project compatibility refused");
            }
        }
    }
    received.clear();
}

fn stop(edges: &mut Edges, authority: &mut Authority, next: &mut NextState<SessionState>) {
    eprintln!("live authority closed: invalid phase or reply evidence");
    edges.faulted = true;
    edges.prepared = None;
    authority.pending = None;
    next.set(SessionState::Closed);
}

// The worker status refresh is before Collect; simulation begins the tick there too.
// Authentication and retirement precede queue collection even during catch-up.
fn collect(
    local: Option<Res<super::controls::LocalControls>>,
    mut commands: Commands,
    links: Links,
    tick: Res<Tick>,
    status: Res<WorkerStatus>,
    lane: Option<Res<Lane>>,
    policy: Res<SessionPolicy>,
    mut authority: ResMut<Authority>,
    mut edges: ResMut<Edges>,
    mut inputs: MessageReader<ReceivedInput>,
    mut facts: MessageWriter<AuthorityFact>,
    mut publications: MessageWriter<Publication>,
    mut next: ResMut<NextState<SessionState>>,
) {
    edges.cue = None;
    edges.settled.clear();
    edges.prepared = None;
    if edges.faulted || tick.current() == 0 {
        inputs.clear();
        return;
    }
    if edges.incarnation != status.incarnation {
        // Worker-owner generations are distinct from authenticated network
        // epochs. Healthy peers keep their admission and current baseline.
        authority.pending = None;
        if status.incarnation.is_some() && authority.renew_worker_generation().is_err() {
            stop(&mut edges, &mut authority, &mut next);
            inputs.clear();
            return;
        }
        // Unacknowledged physical begins survive worker loss; only an accepted
        // acknowledgment or a policy removal consumes/discards them.
        edges.incarnation = status.incarnation;
    }
    let retired: Vec<_> = authority
        .peers
        .keys()
        .filter(|peer| {
            authority
                .identity(**peer)
                .is_none_or(|id| !connected(&links, **peer, id.attempt))
        })
        .copied()
        .collect();
    for peer in retired {
        if let Some(id) = authority.identity(peer) {
            authority.disconnect(peer);
            retirement(
                &mut facts,
                peer,
                id,
                tick.current(),
                PeerRetirementReason::Unknown,
            );
        }
        edges.baselines.remove(&peer);
        if let Ok(mut entity) = commands.get_entity(peer) {
            entity.remove::<Audience>();
        }
    }
    // A native resource change is the ordinary policy path; direct host callers
    // can also use set_policy for an immediate between-phase revocation.
    if authority.next_policy.0 != policy.0 & authority.requested
        && authority.set_policy(*policy).is_err()
    {
        stop(&mut edges, &mut authority, &mut next);
        inputs.clear();
        return;
    }
    if status.incarnation.is_some() {
        let mut candidates: Vec<_> = links.iter().take(ATTEMPTS + 1).collect();
        if candidates.len() > ATTEMPTS {
            stop(&mut edges, &mut authority, &mut next);
            inputs.clear();
            return;
        }
        candidates.sort_by_key(|(entity, id, _, _)| (id.0, entity.to_bits()));
        for (peer, remote, data, protocol) in candidates {
            if authority.identity(peer).is_some() || edges.attempted.contains(&peer) {
                continue;
            }
            let PeerId::Netcode(client_id) = remote.0 else {
                continue;
            };
            if protocol.attempt != client_id {
                continue;
            }
            if edges.attempted.len() == ATTEMPTS {
                stop(&mut edges, &mut authority, &mut next);
                break;
            }
            edges.attempted.insert(peer);
            let previous: Vec<_> = authority
                .peers
                .iter()
                .map(|(peer, state)| (*peer, state.id))
                .collect();
            if let Ok(id) = authority.admit(peer, client_id, &data.0) {
                for (old, old_id) in previous {
                    if authority.identity(old).is_none() {
                        retirement(
                            &mut facts,
                            old,
                            old_id,
                            tick.current(),
                            PeerRetirementReason::Replacement,
                        );
                        edges.baselines.remove(&old);
                        if let Ok(mut entity) = commands.get_entity(old) {
                            entity.remove::<Audience>();
                        }
                    }
                }
                commands.entity(peer).insert(Audience {
                    epoch: id.generation,
                });
                facts.write(AuthorityFact::peer_activated(
                    peer,
                    id.generation,
                    id.player,
                    tick.current(),
                    Instant::now(),
                ));
            }
        }
    }
    if edges.faulted {
        inputs.clear();
        return;
    }
    let Some(lane) = lane else {
        stop(&mut edges, &mut authority, &mut next);
        inputs.clear();
        return;
    };
    if authority.observe_pose(lane.x_mm()).is_err() {
        stop(&mut edges, &mut authority, &mut next);
        inputs.clear();
        return;
    }
    for received in inputs.read().take(INPUTS_PER_TICK) {
        if links.get(received.peer).is_err() {
            continue;
        }
        let input = if authority
            .identity(received.peer)
            .is_some_and(|id| authority.owner == Some(id.player))
        {
            local.as_ref().map_or(received.input, |local| {
                local.input_fixture(received.input, tick.current())
            })
        } else {
            received.input
        };
        let admitted = authority.enqueue(received.peer, input, received.reliable);
        if input != received.input {
            eprintln!(
                "host_validator_fixture control=expired-generation tick={} target={} sequence={} refusal={:?}",
                tick.current(),
                input.target_tick,
                input.sequence,
                admitted.err()
            );
            if admitted != Err(Refusal::Stale) {
                stop(&mut edges, &mut authority, &mut next);
            }
        }
        if let Err(reason) = admitted
            && let Some(id) = authority.identity(received.peer)
        {
            publications.write(Publication::Outcome(PublishOutcome {
                peer: received.peer,
                outcome: InputOutcome {
                    epoch: id.generation,
                    sequence: received.input.sequence,
                    settled_through: authority.frontier(received.peer).unwrap_or(0),
                    tick: tick.current(),
                    request_id: 0,
                    refusal: Some(format!("{reason:?}")),
                },
            }));
        }
    }
    // Bound aggregate work as well as each peer's queue; never retain overflow.
    inputs.clear();
    match authority.collect(tick.current()) {
        Ok(settled) => edges.settled = settled,
        Err(_) => stop(&mut edges, &mut authority, &mut next),
    }
    if authority.policy.0 & 4 == 0 {
        edges.contacts.clear();
    }
}

fn prepare(
    mut local: Option<ResMut<super::controls::LocalControls>>,
    links: Links,
    status: Res<WorkerStatus>,
    lane: Res<Lane>,
    mut authority: ResMut<Authority>,
    mut edges: ResMut<Edges>,
    mut requests: MessageWriter<PreparedExchange>,
    #[cfg(debug_assertions)] mut loss: MessageWriter<crate::server::live::QualifyOwnedWorkerLoss>,
) {
    if edges.faulted || local.as_ref().is_some_and(|local| !local.enabled()) {
        return;
    }
    let Some(incarnation) = status.incarnation else {
        return;
    };
    if edges.incarnation != Some(incarnation) {
        return;
    }
    // Before the first completed solve there is no guest physics view. Require
    // the exact prior completed sample; never fabricate a first-tick pose.
    let Some(sample) = edges.sample else { return };
    if sample.tick.checked_add(1) != Some(authority.tick) || sample.x_mm != lane.x_mm() {
        return;
    }
    let peer = authority
        .peers
        .iter()
        .filter(|(_, p)| authority.owner.is_none_or(|owner| p.id.player == owner))
        .min_by_key(|(_, p)| p.id.player)
        .map(|(entity, _)| *entity);
    let Some(peer) = peer else { return };
    if !connected(&links, peer, authority.peers[&peer].id.attempt) {
        return;
    }
    // The process incarnation scopes the native session correlation. It grants
    // nothing and never substitutes for authenticated player/attempt identity.
    if let Ok(prepared) = authority.prepare(
        peer,
        incarnation,
        status.instance,
        incarnation,
        lane.x_mm(),
        !edges.contacts.is_empty(),
    ) {
        #[cfg(debug_assertions)]
        if local
            .as_mut()
            .is_some_and(|local| local.take_owned_loss(prepared.envelope, prepared.record))
        {
            loss.write(crate::server::live::QualifyOwnedWorkerLoss::for_prepared(
                prepared.envelope,
            ));
        }
        requests.write(PreparedExchange {
            envelope: prepared.envelope,
            record: prepared.record,
        });
        edges.prepared = Some(prepared);
    }
}

fn decide(
    local: Option<Res<super::controls::LocalControls>>,
    links: Links,
    worker: Res<Worker>,
    tick: Res<Tick>,
    status: Res<WorkerStatus>,
    mut authority: ResMut<Authority>,
    mut edges: ResMut<Edges>,
    mut results: MessageReader<WorkerResult>,
    mut effects: MessageWriter<AcceptedMotion>,
    mut publications: MessageWriter<Publication>,
    mut next: ResMut<NextState<SessionState>>,
) {
    let mut replies = results.read();
    let first = replies.next();
    let extra = replies.count();
    let prepared = edges.prepared.take();
    let prepared_peer = prepared.as_ref().map(|value| value.peer);
    let mut request_id = 0;
    let mut refusal = Some(Refusal::Expired);
    if !edges.faulted
        && extra == 0
        && let (Some(prepared), Some(result), Some(incarnation)) =
            (prepared, first, status.incarnation)
        && result.tick == tick.current()
        && worker.incarnation() == Some(incarnation)
        && status.instance == prepared.envelope.instance
        && connected(&links, prepared.peer, prepared.attempt)
    {
        if let Outcome::Reply(reply) = result.result.outcome {
            // The actual returned reply must pass the unchanged validator before
            // an explicitly enabled native fixture can alter its private copy.
            let fixture = if authority
                .validate_decision(
                    &prepared,
                    result.result.envelope,
                    reply,
                    tick.current(),
                    incarnation,
                )
                .is_ok()
            {
                local
                    .as_ref()
                    .and_then(|local| local.reply_fixture(reply, tick.current()))
            } else {
                None
            };
            let before = (
                authority.revision,
                authority.position,
                authority.owner,
                authority
                    .peers
                    .get(&prepared.peer)
                    .and_then(|peer| authority.players.get(&peer.id.player))
                    .map(|player| (player.steps, player.hits)),
            );
            let candidate = fixture.map_or(reply, |(record, _)| record);
            match authority.decide(
                &prepared,
                result.result.envelope,
                candidate,
                tick.current(),
                incarnation,
            ) {
                Ok(commit) => {
                    if fixture.is_some() {
                        eprintln!("host validator unexpectedly accepted a qualification fixture");
                        stop(&mut edges, &mut authority, &mut next);
                        return;
                    }
                    request_id = commit.request;
                    refusal = None;
                    effects.write(AcceptedMotion {
                        tick: commit.tick,
                        request_id: commit.request,
                        direction: match commit.direction {
                            -1 => Direction::Left,
                            0 => Direction::Stationary,
                            1 => Direction::Right,
                            _ => unreachable!("validated direction"),
                        },
                    });
                    if commit.contact_ack {
                        edges.cue = edges.contacts.pop_front();
                    }
                }
                Err(reason) => {
                    refusal = Some(reason);
                    let after = (
                        authority.revision,
                        authority.position,
                        authority.owner,
                        authority
                            .peers
                            .get(&prepared.peer)
                            .and_then(|peer| authority.players.get(&peer.id.player))
                            .map(|player| (player.steps, player.hits)),
                    );
                    if let Some((_, control)) = fixture
                        && reason == Refusal::Reply
                        && before == after
                    {
                        eprintln!(
                            "host_validator_fixture control={control} tick={} request={} refusal=Reply unchanged=true",
                            tick.current(),
                            prepared.envelope.request
                        );
                    } else {
                        // An unexpected invalid actual reply still closes safely.
                        stop(&mut edges, &mut authority, &mut next);
                    }
                }
            }
        }
    } else if extra != 0 {
        stop(&mut edges, &mut authority, &mut next);
    }
    // A missed result closes this request only. No cached movement is repeated.
    authority.pending = None;
    for settled in &edges.settled {
        let Some(id) = authority.identity(settled.peer) else {
            continue;
        };
        if !connected(&links, settled.peer, id.attempt) {
            continue;
        }
        // Control transitions are native admission decisions; movement outcomes
        // must name the actual accepted worker request for this actor.
        let motion = matches!(settled.action, Action::Move(_));
        let reason = settled.refusal.or_else(|| {
            if !motion {
                None
            } else if prepared_peer != Some(settled.peer) {
                Some(Refusal::NotOwner)
            } else {
                refusal
            }
        });
        publications.write(Publication::Outcome(PublishOutcome {
            peer: settled.peer,
            outcome: InputOutcome {
                epoch: id.generation,
                sequence: settled.sequence,
                settled_through: authority.frontier(settled.peer).unwrap_or(0),
                tick: tick.current(),
                request_id: if motion && reason.is_none() {
                    request_id
                } else {
                    0
                },
                refusal: reason.map(|value| format!("{value:?}")),
            },
        }));
    }
}

fn publish(
    tick: Res<Tick>,
    links: Links,
    authority: Res<Authority>,
    mut edges: ResMut<Edges>,
    mut samples: MessageReader<LaneSample>,
    mut publications: MessageWriter<Publication>,
    mut facts: MessageWriter<AuthorityFact>,
    mut next: ResMut<NextState<SessionState>>,
) {
    let mut current = samples.read();
    let sample = current.next().copied();
    let extra = current.count();
    if edges.faulted {
        return;
    }
    let Some(sample) = sample.filter(|sample| sample.tick == tick.current() && extra == 0) else {
        edges.faulted = true;
        next.set(SessionState::Closed);
        return;
    };
    edges.sample = Some(sample);
    let canonical = ConfirmedState {
        tick: sample.tick,
        body_id: BODY_ID,
        position_mm: [sample.x_mm, 0, 0],
        owner: authority.owner(),
        revision: authority.revision(),
        contacts: sample.contacts,
    };
    facts.write(AuthorityFact::Snapshot(canonical));
    if let Some((_, id)) = edges.cue {
        facts.write(AuthorityFact::CommittedCue {
            tick: sample.tick,
            id,
        });
    }
    for (&peer, admitted) in &authority.peers {
        if !connected(&links, peer, admitted.id.attempt)
            || !authority
                .admission
                .is_current(admitted.id.player, admitted.id.attempt)
        {
            continue;
        }
        let baseline = *edges.baselines.entry(peer).or_insert(sample.tick);
        // The one public lane is visible to every currently admitted session peer.
        // Guest read grants do not grant client authority or hide the shared scene.
        publications.write(Publication::State(PublishState {
            peer,
            epoch: admitted.id.generation,
            state: canonical,
        }));
        if authority.policy.0 & 4 != 0
            && let Some((origin, id)) = edges.cue
            && origin > baseline
        {
            publications.write(Publication::Cue(PublishCue {
                peer,
                cue: ContactCue {
                    epoch: admitted.id.generation,
                    tick: sample.tick,
                    id,
                },
            }));
        }
    }
    if sample.began && authority.policy.0 & 4 != 0 {
        if edges.contacts.len() == CONTACTS || edges.next_contact == u64::MAX {
            edges.faulted = true;
            next.set(SessionState::Closed);
            return;
        }
        edges.next_contact += 1;
        let id = edges.next_contact;
        edges.contacts.push_back((sample.tick, id));
    }
}

fn connected(links: &Links, peer: Entity, attempt: u64) -> bool {
    links.get(peer).is_ok_and(|(_, remote, _, approval)| {
        remote.0 == PeerId::Netcode(attempt) && approval.attempt == attempt
    })
}

fn retirement(
    facts: &mut MessageWriter<AuthorityFact>,
    peer: Entity,
    id: Admitted,
    tick: u64,
    reason: PeerRetirementReason,
) {
    facts.write(AuthorityFact::peer_retired(
        PeerRetirement {
            tick,
            peer,
            epoch: id.generation,
            player: id.player,
            reason,
            timeout_seconds: crate::shared::networking::connection::CONNECTION_TIMEOUT_SECONDS
                as u32,
            idle_milliseconds: None,
        },
        Instant::now(),
        None,
    ));
}

fn retire(
    mut commands: Commands,
    mut authority: ResMut<Authority>,
    mut edges: ResMut<Edges>,
    mut facts: MessageWriter<AuthorityFact>,
) {
    let peers: Vec<_> = authority.peers.keys().copied().collect();
    for peer in peers {
        if let Some(id) = authority.identity(peer) {
            authority.disconnect(peer);
            retirement(
                &mut facts,
                peer,
                id,
                authority.tick,
                PeerRetirementReason::Unknown,
            );
        }
        if let Ok(mut entity) = commands.get_entity(peer) {
            entity.remove::<Audience>();
        }
    }
    authority.pending = None;
    edges.prepared = None;
    edges.contacts.clear();
    edges.baselines.clear();
    edges.sample = None;
}
