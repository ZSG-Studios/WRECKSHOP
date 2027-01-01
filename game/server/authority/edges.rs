//! Reviewed native adapters. No transport message or guest result is an effect.
use super::protocol_diagnostics::{DeliveryPhase, IssuedAttempts, RefusalLookup};
use super::*;
use crate::server::{
    live::{
        AcknowledgedContact, AuthorityFact, LaneSample, PeerRetirement, PeerRetirementReason,
        PreparedExchange, Publication, ReplyContact, ReviewedAuthorityEdges, WorkerResult,
        WorkerStatus,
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
// Per-peer bounds. Moves above this in one tick are dropped. A Take or Release
// is sent once, so only the backlog bound below limits those.
const PEER_INPUTS: usize = 1024;
// An honest client offers at most nine inputs per movement (eight replays and
// the new one) at 60 Hz. A stall just short of the 10 s connection timeout can
// deliver them all at once, so only a larger backlog disconnects. Refused
// inputs get the same allowance.
const PEER_BURST: usize = 10 * 60 * 9;
// What a backlog drains by each tick: the sustained rate a peer may keep up.
const PEER_DECAY: usize = 16;
// Each refusal outcome is a reliable message the peer may never acknowledge.
const PEER_OUTCOMES: usize = 1024;
// A client announces its version once per connection.
const PEER_CLAIMS: usize = 16;
// Never starves a peer that stays inside its own bound.
#[cfg(all(debug_assertions, feature = "gameplay-trial"))]
const INPUTS_PER_TICK: usize = MAX_PEERS * PEER_BURST;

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
    #[cfg(all(windows, debug_assertions))]
    contact_read: Option<super::contact_read_observer::ContactReadObservation>,
    settled: Vec<Settled>,
    contacts: VecDeque<(u64, u64)>,
    next_contact: u64,
    collect_ordinal: u64,
    cue: Option<(u64, u64)>,
    faulted: bool,
    budgets: HashMap<Entity, Budget>,
}

#[derive(Default)]
struct Budget {
    /// Offered this tick.
    inputs: usize,
    /// Offered and not yet drained.
    backlog: usize,
    /// Refused and not yet drained.
    refusals: usize,
}

pub(super) fn install(app: &mut App) {
    // The optional selected application parameter remains valid in ordinary
    // feature-enabled builds, where no SelectedGame is installed.
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    app.add_message::<crate::server::live::gameplay::Decoded>();
    app.init_resource::<super::peer_timing::PeerTiming>()
        .add_systems(
            PreUpdate,
            super::peer_timing::capture
                .after(lightyear::prelude::ConnectionSystems::Receive)
                .before(versions),
        );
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
    associations: Res<IssuedAttempts>,
    mut received: MessageReader<ReceivedVersion>,
    mut facts: MessageWriter<AuthorityFact>,
    mut authority: ResMut<Authority>,
    mut edges: ResMut<Edges>,
) {
    let mut claims = HashMap::<Entity, usize>::new();
    for claim in received.read() {
        let Ok((remote, data)) = links.get(claim.peer) else {
            continue;
        };
        let offered = claims.entry(claim.peer).or_default();
        *offered += 1;
        if *offered > PEER_CLAIMS {
            if *offered == PEER_CLAIMS + 1 {
                eprintln!("movement peer refused: too many version claims");
                let tick = authority.tick;
                expel(&mut commands, &mut authority, &mut edges, &mut facts, claim.peer, tick);
            }
            continue;
        }
        let PeerId::Netcode(attempt) = remote.0 else {
            continue;
        };
        let mut authentication = Admission::default();
        let authenticated = authentication
            .admit(attempt, &data.0)
            .map_err(|_| Refusal::Authentication);
        let approval = authenticated
            .as_ref()
            .map_err(|_| Refusal::Authentication)
            .and_then(|_| {
                // `install` already pinned `expected.schema` to this Host's build.
                ProtocolApproval::compare(
                    attempt,
                    claim.schema,
                    expected.schema,
                    claim.digest,
                    expected.digest,
                )
            });
        match approval {
            Ok(approval)
                if !edges.attempted.contains(&claim.peer)
                    || authority.identity(claim.peer).is_some() =>
            {
                commands.entity(claim.peer).insert(approval);
            }
            _ => {
                let participating = (!edges.attempted.contains(&claim.peer))
                    .then(|| authority.identity(claim.peer).is_some());
                let pre_join = participating == Some(false);
                let tick = authority.tick;
                let mismatch = tick > 0
                    && super::protocol_diagnostics::observed_mismatch(
                        authenticated.is_ok(),
                        pre_join,
                        expected.schema,
                        claim.schema,
                        expected.digest,
                        claim.digest,
                    );
                if mismatch {
                    if let Ok(identity) = authenticated.as_ref() {
                        let lookup = associations.refuse_observed(attempt, identity.player);
                        let binding = match &lookup {
                            RefusalLookup::Matched(binding) => Some(binding),
                            _ => None,
                        };
                        associations.observe(
                            DeliveryPhase::AuthenticatedMismatchPrejoin,
                            binding,
                            Some(tick),
                        );
                        match lookup {
                            RefusalLookup::Matched(binding) => {
                                let observe = |phase| {
                                    associations.observe(phase, Some(&binding), Some(tick));
                                };
                                observe(DeliveryPhase::LookupMatched);
                                if let Some(fact) = AuthorityFact::protocol_refused(
                                    tick,
                                    &binding.evidence_id,
                                    expected.digest,
                                    claim.digest,
                                ) {
                                    facts.write(fact);
                                    observe(DeliveryPhase::FactConstructed);
                                    observe(DeliveryPhase::FactQueued);
                                } else {
                                    observe(DeliveryPhase::ConstructionUnavailable);
                                    observe(DeliveryPhase::FactNotQueued);
                                }
                            }
                            RefusalLookup::MissingOrConsumed => associations.observe(
                                DeliveryPhase::LookupMissingOrConsumed,
                                None,
                                Some(tick),
                            ),
                            RefusalLookup::Unavailable => associations.observe(
                                DeliveryPhase::LookupUnavailable,
                                None,
                                Some(tick),
                            ),
                        }
                    }
                } else {
                    let phase = if authenticated.is_err() {
                        DeliveryPhase::AuthenticationRefused
                    } else if participating == Some(true) {
                        DeliveryPhase::AlreadyParticipating
                    } else if tick > 0 && pre_join {
                        DeliveryPhase::NotAMismatch
                    } else {
                        DeliveryPhase::VersionUnavailable
                    };
                    associations.observe(phase, None, Some(tick));
                }
                expel(&mut commands, &mut authority, &mut edges, &mut facts, claim.peer, tick);
                eprintln!("movement project compatibility refused");
            }
        }
    }
    received.clear();
}

/// Retire and disconnect one connected peer; it is never admitted again.
fn expel(
    commands: &mut Commands,
    authority: &mut Authority,
    edges: &mut Edges,
    facts: &mut MessageWriter<AuthorityFact>,
    peer: Entity,
    tick: u64,
) {
    if let Some(id) = authority.identity(peer) {
        authority.disconnect(peer);
        retirement(facts, peer, id, tick, PeerRetirementReason::Unknown, None, None);
    }
    edges.baselines.remove(&peer);
    if edges.attempted.len() < ATTEMPTS {
        edges.attempted.insert(peer);
    }
    commands.entity(peer).remove::<(ProtocolApproval, Audience)>();
    commands.trigger(Disconnect { entity: peer });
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
    mut peer_timing: ResMut<super::peer_timing::PeerTiming>,
    native_servers: Query<(Entity, &lightyear::prelude::server::NetcodeServer)>,
    native_real: Res<Time<Real>>,
    mut commands: Commands,
    links: Links,
    tick: Res<Tick>,
    status: Res<WorkerStatus>,
    lane: Option<Res<Lane>>,
    #[cfg(all(windows, debug_assertions))] (mut policy, mut contact_case): (
        ResMut<SessionPolicy>, Option<ResMut<super::contact_denial_policy::ContactDenialPolicy>>,
    ),
    #[cfg(not(all(windows, debug_assertions)))] policy: Res<SessionPolicy>,
    mut authority: ResMut<Authority>,
    mut edges: ResMut<Edges>,
    #[cfg(not(all(debug_assertions, feature = "gameplay-trial")))] mut inputs: MessageReader<
        ReceivedInput,
    >,
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))] (mut inputs, mut gameplay): (
        MessageReader<ReceivedInput>,
        crate::server::live::gameplay::GameplayIntake,
    ),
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
            let timeout = peer_timing.take(peer, id);
            // Only the peer's own disconnect packet makes a leave clean.
            let reason = if peer_timing.take_leave(peer, id) && timeout.is_none() {
                PeerRetirementReason::Clean
            } else {
                PeerRetirementReason::Unknown
            };
            retirement(&mut facts, peer, id, tick.current(), reason, timeout, None);
        }
        edges.baselines.remove(&peer);
        if let Ok(mut entity) = commands.get_entity(peer) {
            entity.remove::<Audience>();
        }
    }
    // A native resource change is the ordinary policy path; direct host callers
    // can also use set_policy for an immediate between-phase revocation.
    #[cfg(all(windows, debug_assertions))]
    if contact_case.as_deref_mut().is_some_and(|case| case.before_collect(&mut authority, &mut policy, tick.current()).is_err()) {
        stop(&mut edges, &mut authority, &mut next);
        inputs.clear();
        return;
    }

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
        // A link that no longer exists cannot be offered again, so only links
        // still alive count against the bound. A live refused link stays.
        edges
            .attempted
            .retain(|peer| commands.get_entity(*peer).is_ok());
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
            match authority.admit(peer, client_id, &data.0) {
                Ok(id) => {
                    let mut native_join = None;
                    for (old, old_id) in previous {
                        if authority.identity(old).is_none() {
                            let join = super::peer_timing::NativeJoin {
                                old_peer: old.to_bits(),
                                old_epoch: old_id.generation,
                                new_peer: peer.to_bits(),
                                new_epoch: id.generation,
                                player: id.player,
                            };
                            let native = (old_id.player == id.player)
                                .then(|| peer_timing.direct(&native_servers, &native_real, old))
                                .flatten();
                            native_join = native.map(|_| join);
                            retirement(
                                &mut facts,
                                old,
                                old_id,
                                tick.current(),
                                PeerRetirementReason::Replacement,
                                None,
                                native.map(|reading| (reading, join)),
                            );
                            edges.baselines.remove(&old);
                            if let Ok(mut entity) = commands.get_entity(old) {
                                entity.remove::<Audience>();
                            }
                            if old_id.player == id.player {
                                crate::server::live::mark_replacement_transport(
                                    &mut commands,
                                    old,
                                    old_id.attempt,
                                    join,
                                );
                            }
                            commands.trigger(Disconnect { entity: old });
                            if old_id.player == id.player {
                                crate::server::live::confirm_replacement_transport(&mut commands, old);
                            }
                        }
                    }
                    #[cfg(all(windows, debug_assertions))]
                    if let Some(fact) =
                        authority.contact_denial_slot_fact(peer, tick.current(), remote.0)
                    {
                        facts.write(fact);
                    }
                    commands.entity(peer).insert(Audience {
                        epoch: id.generation,
                    });
                    facts.write(
                        admitted_fact(peer, id, tick.current())
                        .with_native_activation(
                            peer_timing.direct(&native_servers, &native_real, peer),
                            native_join,
                        ),
                    );
                }
                Err(reason) => {
                    eprintln!("movement admission refused: {reason:?}");
                    expel(&mut commands, &mut authority, &mut edges, &mut facts, peer, tick.current());
                }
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
    // Keep each owned selected call alongside its exact ordinary value. No
    // equality lookup, second reader, or reconstruction from nearby callbacks.
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    let mut selected = gameplay.begin(&tick, authority.tick, &mut facts, |decoded| {
        let (peer, _, _) = decoded.ordinary();
        authority.identity(peer).map(|id| id.player)
    });
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    let mut calls = Vec::new();
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
    let received_batch: Vec<(
        ReceivedInput,
        Option<crate::server::live::trial_application::GameplayCall>,
    )> = if let Some(game) = selected.as_deref_mut() {
        for _ in 0..INPUTS_PER_TICK {
            let Some(call) = game.pop() else { break };
            calls.push((call.ordinary(), Some(call)));
        }
        calls
    } else {
        inputs
            .read()
            .map(|value| {
                (
                    ReceivedInput {
                        peer: value.peer,
                        input: value.input,
                        reliable: value.reliable,
                    },
                    None,
                )
            })
            .collect()
    };
    #[cfg(not(all(debug_assertions, feature = "gameplay-trial")))]
    let received_batch = inputs.read().copied();
    edges.budgets.retain(|_, budget| {
        budget.inputs = 0;
        budget.backlog = budget.backlog.saturating_sub(PEER_DECAY);
        budget.refusals = budget.refusals.saturating_sub(PEER_DECAY);
        budget.backlog != 0 || budget.refusals != 0
    });
    for received in received_batch {
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        let (received, mut call) = received;
        if links.get(received.peer).is_err() {
            continue;
        }
        let budget = edges.budgets.entry(received.peer).or_default();
        budget.inputs += 1;
        budget.backlog = budget.backlog.saturating_add(1);
        let (offered, backlog) = (budget.inputs, budget.backlog);
        if backlog > PEER_BURST {
            // The link query still sees this peer until the commands apply.
            if backlog == PEER_BURST + 1 {
                eprintln!("movement peer refused: too many inputs");
                let tick = tick.current();
                expel(&mut commands, &mut authority, &mut edges, &mut facts, received.peer, tick);
            }
            continue;
        }
        if offered > PEER_INPUTS && !received.reliable {
            continue;
        }
        let identity = authority.identity(received.peer);
        let raw_source = identity.and_then(|id| {
            let ordinal = edges.collect_ordinal.checked_add(1)?;
            edges.collect_ordinal = ordinal;
            Some(super::provenance::CollectedInput {
                collect_ordinal: ordinal,
                peer: received.peer,
                player: id.player,
                epoch: received.input.epoch,
                input_sequence: received.input.sequence,
                target_tick: received.input.target_tick,
                collected_tick: tick.current(),
                action: received.input.action,
            })
        });
        if identity.is_some() {
            #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
            let paired = selected
                .as_deref_mut()
                .zip(call.as_ref())
                .map(|(game, call)| game.collected(call, tick.current(), raw_source));
            #[cfg(not(all(debug_assertions, feature = "gameplay-trial")))]
            let paired: Option<AuthorityFact> = None;
            facts.write(paired.unwrap_or(AuthorityFact::HostInputCollected {
                source: raw_source,
                peer: received.peer,
                epoch: received.input.epoch,
                input_sequence: received.input.sequence,
                target_tick: received.input.target_tick,
                collected_tick: tick.current(),
            }));
        }
        let input = if identity.is_some_and(|id| authority.owner == Some(id.player)) {
            local.as_ref().map_or(received.input, |local| {
                local.input_fixture(received.input, tick.current())
            })
        } else {
            received.input
        };
        let source = (input == received.input).then_some(raw_source).flatten();
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        let mut coalesced = false;
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        let admitted = if input == received.input {
            authority
                .enqueue_with_origin(received.peer, input, received.reliable, source, &mut call)
                .map(|queued| {
                    coalesced = !queued;
                })
        } else {
            authority.enqueue_observed(received.peer, input, received.reliable, source)
        };
        #[cfg(not(all(debug_assertions, feature = "gameplay-trial")))]
        let admitted = authority.enqueue_observed(received.peer, input, received.reliable, source);
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        if coalesced && let Some((game, original)) = selected.as_deref_mut().zip(call.take()) {
            game.observe_settled(
                original.into_settlement_origin(),
                tick.current(),
                crate::server::live::trial_application::SettledOutcome::Coalesced,
                None,
                |fact| {
                    facts.write(fact);
                },
            );
        }
        // Only this genuine refusal is known here. Queue admission is not a
        // successful selection/coalescing result and cannot be reported as one.
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        if input == received.input
            && admitted.is_err()
            && let Some((game, call)) = selected.as_deref_mut().zip(call.as_ref())
        {
            game.disposition(
                call,
                tick.current(),
                crate::shared::trial::trial_ledger::Outcome::Refused,
                None,
                |fact| {
                    facts.write(fact);
                },
            );
        }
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
            let refused = &mut edges.budgets.entry(received.peer).or_default().refusals;
            *refused += 1;
            // Refusals never exceed the backlog, so the burst bound above covers
            // them. Only their reliable messages need a smaller cap.
            if *refused > PEER_OUTCOMES {
                continue;
            }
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
    for applied in authority.drain_applied_takes() {
        facts.write(AuthorityFact::OwnershipApplied(applied));
    }
    if authority.policy.0 & 4 == 0 {
        edges.contacts.clear();
    }
}

fn prepare(
    mut local: Option<ResMut<super::controls::LocalControls>>,
    #[cfg(all(windows, debug_assertions))] contact_case: Option<Res<super::contact_denial_policy::ContactDenialPolicy>>,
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
        #[cfg(all(windows, debug_assertions))]
        {
            edges.contact_read = contact_case.as_deref().and_then(|case| {
                if case.denied_begin_tick() != Some(sample.tick) && case.second_begin_tick() != Some(sample.tick) { return None; }
                super::contact_read_observer::ContactReadObservation::prepared(
                    case.scope(), &prepared, sample, BODY_ID, authority.peers.get(&peer)?.id.player,
                    edges.contacts.front().is_some_and(|(begin, _)| *begin == sample.tick))
            });
        }
        edges.prepared = Some(prepared);
    }
}

fn decide(
    #[cfg(all(debug_assertions, feature = "gameplay-trial"))] mut selected_game: Option<
        ResMut<crate::server::live::gameplay::SelectedGame>,
    >,
    local: Option<Res<super::controls::LocalControls>>,
    mut peer_timing: ResMut<super::peer_timing::PeerTiming>,
    native_servers: Query<(Entity, &lightyear::prelude::server::NetcodeServer)>,
    native_real: Res<Time<Real>>,
    links: Links,
    worker: Option<Res<Worker>>,
    tick: Res<Tick>,
    status: Res<WorkerStatus>,
    mut authority: ResMut<Authority>,
    mut edges: ResMut<Edges>,
    mut results: MessageReader<WorkerResult>,
    mut effects: MessageWriter<AcceptedMotion>,
    mut facts: MessageWriter<AuthorityFact>,
    mut publications: MessageWriter<Publication>,
    mut next: ResMut<NextState<SessionState>>,
) {
    let mut replies = results.read();
    let first = replies.next();
    let extra = replies.count();
    let prepared = edges.prepared.take();
    #[cfg(all(windows, debug_assertions))]
    let contact_read = edges.contact_read.take();
    let prepared_peer = prepared.as_ref().map(|value| value.peer);
    let mut request_id = 0;
    let mut refusal = Some(Refusal::Expired);
    if !edges.faulted
        && extra == 0
        && let (Some(prepared), Some(result), Some(incarnation)) =
            (prepared, first, status.incarnation)
        && result.tick == tick.current()
        && worker.as_ref().and_then(|worker| worker.incarnation()) == Some(incarnation)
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
                    #[cfg(all(windows, debug_assertions))]
                    if let (Some(observed), Some(pid)) = (contact_read, result.result.worker_pid)
                        && status.pid == Some(pid) {
                        observed.validated(&prepared, result.result.envelope, reply, &commit, pid);
                    }

                    request_id = commit.request;
                    refusal = None;
                    let direction = match commit.direction {
                        -1 => Direction::Left,
                        0 => Direction::Stationary,
                        1 => Direction::Right,
                        _ => unreachable!("validated direction"),
                    };
                    if commit.direction != 0 {
                        effects.write(AcceptedMotion {
                            source: authority.take_applied_motion_source(&commit),
                            tick: commit.tick,
                            request_id: commit.request,
                            direction,
                        });
                    }
                    let acknowledgement = if commit.contact_ack {
                        edges.cue = edges.contacts.pop_front();
                        ReplyContact::Acknowledged(edges.cue.map(|(begin_tick, cue_id)| {
                            AcknowledgedContact {
                                body_id: BODY_ID,
                                begin_tick,
                                cue_id,
                            }
                        }))
                    } else {
                        ReplyContact::None
                    };
                    facts.write(AuthorityFact::validated_worker_reply(
                        commit.tick,
                        commit.request,
                        incarnation,
                        direction,
                        acknowledgement,
                    ));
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
    for settled in &mut edges.settled {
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
                Some(unprepared_refusal(authority.owner, id.player))
            } else {
                refusal
            }
        });
        #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
        if let Some(game) = selected_game.as_deref_mut() {
            use crate::server::live::trial_application::{SettledOutcome, SettlementOrigin};
            game.observe_settled(
                settled
                    .origin
                    .take()
                    .unwrap_or_else(SettlementOrigin::unavailable),
                tick.current(),
                if reason.is_some() {
                    SettledOutcome::Refused
                } else {
                    SettledOutcome::Selected
                },
                None,
                |fact| {
                    facts.write(fact);
                },
            );
        }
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

/// Why a move that got no worker call this tick was refused.
fn unprepared_refusal(owner: Option<u64>, player: u64) -> Refusal {
    if owner == Some(player) {
        Refusal::Busy
    } else {
        Refusal::NotOwner
    }
}

fn publish(
    tick: Res<Tick>,
    links: Links,
    authority: Res<Authority>,
    #[cfg(all(windows, debug_assertions))] mut contact_case: Option<ResMut<super::contact_denial_policy::ContactDenialPolicy>>,
    presentation: Option<Res<super::presentation::ViewerPresentation>>,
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
    #[cfg(all(windows, debug_assertions))]
    if contact_case.as_deref_mut().is_some_and(|case| case.on_sample(sample, authority.policy).is_err()) {
        edges.faulted = true;
        next.set(SessionState::Closed);
        return;
    }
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
        // Project only the explicitly bound game viewer, after existing audience checks.
        publications.write(Publication::State(PublishState {
            peer,
            epoch: admitted.id.generation,
            state: super::presentation::project_state(
                presentation.as_deref(),
                admitted.id.player,
                canonical,
            ),
        }));
        if authority.policy.0 & 4 != 0
            && let Some((origin, id)) = edges.cue
            && origin > baseline
        {
            let current = ContactCue {
                epoch: admitted.id.generation,
                tick: sample.tick,
                id,
            };
            if let Some(cue) = super::presentation::project_cue(
                presentation.as_deref(),
                admitted.id.player,
                Some(current),
            ) {
                publications.write(Publication::Cue(PublishCue { peer, cue }));
            }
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

// Shared post-admission fact: the caller must have obtained this identity from
// the successful ordinary admission. Native timing decoration stays at collect.
fn admitted_fact(peer: Entity, id: Admitted, tick: u64) -> AuthorityFact {
    AuthorityFact::peer_activated(peer, id.generation, id.player, tick, Instant::now())
}

/// Test-only ordinary admission seam, without worker-generation renewal.
/// Uses actual connected link components and successful Authority::admit;
/// publishes no success when any prerequisite or admission fails.
#[cfg(test)]
pub(super) fn admit_connected_for_test(
    authority: &mut Authority,
    world: &mut World,
    peer: Entity,
    tick: u64,
) -> Result<Admitted, Refusal> {
    if tick == 0
        || !world.contains_resource::<Messages<AuthorityFact>>()
        || world.get::<Connected>(peer).is_none()
        || world.get::<ClientOf>(peer).is_none()
    {
        return Err(Refusal::Authentication);
    }
    let (attempt, data) = {
        let remote = world.get::<RemoteId>(peer).ok_or(Refusal::Authentication)?;
        let PeerId::Netcode(attempt) = remote.0 else {
            return Err(Refusal::Authentication);
        };
        let approval = world.get::<ProtocolApproval>(peer).ok_or(Refusal::Authentication)?;
        if approval.attempt != attempt {
            return Err(Refusal::Authentication);
        }
        let data = world.get::<TokenUserData>(peer).ok_or(Refusal::Authentication)?.0;
        (attempt, data)
    };
    let id = authority.admit(peer, attempt, &data)?;
    world.resource_mut::<Messages<AuthorityFact>>().write(admitted_fact(peer, id, tick));
    Ok(id)
}

#[cfg(test)]
mod peer_bounds {
    use super::*;
    use crate::server::simulation::Tick;
    use crate::shared::networking::{Action, InputIntent};
    use bevy::ecs::{system::RunSystemOnce, world::CommandQueue};

    #[derive(Resource, Default)]
    struct Dropped(Vec<Entity>);

    struct Host {
        world: World,
        tick: u64,
    }

    impl Host {
        fn new() -> Self {
            let mut world = World::new();
            let mut queue = CommandQueue::default();
            let lane =
                crate::shared::physics::lane::spawn(&mut Commands::new(&mut queue, &world), 750);
            queue.apply(&mut world);
            world.insert_resource(lane);
            world.insert_resource(WorkerStatus {
                instance: 1,
                incarnation: Some(1),
                pid: Some(1),
                dropped_telemetry: 0,
            });
            world.insert_resource(SessionPolicy(7));
            world.insert_resource(Authority::from_policy(SessionPolicy(7), RequestedGrants(7)));
            world.insert_resource(ProjectVersion {
                schema: 1,
                digest: [1; 32],
            });
            world.init_resource::<super::super::protocol_diagnostics::IssuedAttempts>();
            world.init_resource::<super::super::peer_timing::PeerTiming>();
            world.init_resource::<Time<Real>>();
            world.init_resource::<Edges>();
            world.init_resource::<Messages<ReceivedInput>>();
            world.init_resource::<Messages<ReceivedVersion>>();
            world.init_resource::<Messages<AuthorityFact>>();
            world.init_resource::<Messages<Publication>>();
            #[cfg(all(debug_assertions, feature = "gameplay-trial"))]
            world.init_resource::<Messages<crate::server::live::gameplay::Decoded>>();
            world.init_resource::<NextState<SessionState>>();
            world.init_resource::<Dropped>();
            world.add_observer(|event: On<Disconnect>, mut dropped: ResMut<Dropped>| {
                dropped.0.push(event.entity);
            });
            Self { world, tick: 0 }
        }

        fn link(&mut self, player: u64, attempt: u64) -> Entity {
            let mut data = [0; lightyear::netcode::USER_DATA_BYTES];
            data[..8].copy_from_slice(b"WRECKS01");
            data[8..16].copy_from_slice(&player.to_le_bytes());
            data[16..24].copy_from_slice(&attempt.to_le_bytes());
            self.world
                .spawn((
                    ClientOf,
                    RemoteId(PeerId::Netcode(attempt)),
                    TokenUserData(data),
                    ProtocolApproval::compare(attempt, 1, 1, [1; 32], [1; 32]).unwrap(),
                ))
                .insert(Connected)
                .id()
        }

        fn collect(&mut self) {
            self.tick += 1;
            self.world.insert_resource(Tick::at(self.tick));
            self.world.run_system_once(collect).unwrap();
            self.world.resource_mut::<Messages<ReceivedInput>>().clear();
        }

        /// `count` moves; a wrong `epoch` makes the Host refuse every one.
        fn offer(&mut self, peer: Entity, epoch: u64, count: usize) {
            let target_tick = self.tick + 2;
            let mut inputs = self.world.resource_mut::<Messages<ReceivedInput>>();
            for sequence in 1..=count as u64 {
                inputs.write(ReceivedInput {
                    peer,
                    input: InputIntent {
                        epoch,
                        sequence,
                        target_tick,
                        action: Action::Move(0),
                    },
                    reliable: false,
                });
            }
        }

        fn epoch(&self, peer: Entity) -> Option<u64> {
            self.world
                .resource::<Authority>()
                .identity(peer)
                .map(|id| id.generation)
        }

        fn dropped(&self) -> &[Entity] {
            &self.world.resource::<Dropped>().0
        }

        /// Outcome messages written to `peer` so far; nothing drops them here.
        fn outcomes(&self, peer: Entity) -> usize {
            let messages = self.world.resource::<Messages<Publication>>();
            messages
                .get_cursor()
                .read(messages)
                .filter(|publication| {
                    matches!(publication, Publication::Outcome(sent) if sent.peer == peer)
                })
                .count()
        }
    }

    include!("cases/edges/flooding_peer_is_disconnected_without_starving_others.rs");
    include!("cases/edges/refused_admission_disconnects_only_that_link.rs");
    include!("cases/edges/sustained_refused_inputs_disconnect_the_peer.rs");
    include!("cases/edges/stalled_peer_delivery_keeps_the_connection.rs");
    include!("cases/edges/version_claim_flood_disconnects_the_peer.rs");
    include!("cases/edges/unprepared_owner_is_told_busy.rs");
    include!("cases/edges/closed_links_free_their_attempt_slots.rs");
    include!("cases/edges/reliable_action_survives_the_per_tick_input_bound.rs");
    include!("cases/edges/only_a_received_disconnect_retires_clean.rs");
    include!("cases/edges/replaced_connection_is_disconnected.rs");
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
    native_timeout: Option<super::peer_timing::TimeoutProof>,
    native_rejoin: Option<(
        super::peer_timing::NativeReading,
        super::peer_timing::NativeJoin,
    )>,
) {
    let observed_timeout = native_timeout.filter(|_| reason == PeerRetirementReason::Unknown);
    let reason = if observed_timeout.is_some() {
        PeerRetirementReason::Timeout
    } else {
        reason
    };
    let fact = AuthorityFact::peer_retired(
        PeerRetirement {
            tick,
            peer,
            epoch: id.generation,
            player: id.player,
            reason,
            timeout_seconds: observed_timeout.map_or(
                crate::shared::networking::connection::CONNECTION_TIMEOUT_SECONDS as u32,
                |proof| proof.timeout_seconds,
            ),
            idle_milliseconds: observed_timeout.and_then(|proof| proof.idle_milliseconds),
        },
        Instant::now(),
        None,
    );
    facts.write(fact.with_native_retirement(native_rejoin));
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
                None,
                None,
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
