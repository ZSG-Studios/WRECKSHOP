//! Native authority only. Transport input and guest output are proposals.
use crate::{
    runtime::bindings::{Record, live::Envelope},
    shared::networking::{
        Action, InputIntent,
        connection::{Admission, Admitted},
    },
};
use bevy::prelude::*;
use lightyear::netcode::USER_DATA_BYTES;
use std::collections::{HashMap, VecDeque};
pub(super) mod controls;
mod edges;
pub(super) mod issuer;
#[cfg(test)]
mod tests;
const MAX_PEERS: usize = 64;
const QUEUE: usize = 64;
const HISTORY: usize = 128;
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    Authentication,
    Limit,
    Stale,
    ChangedDuplicate,
    Window,
    Late,
    Direction,
    Delivery,
    Denied,
    NotOwner,
    Busy,
    Overflow,
    Reply,
    Expired,
}
#[derive(Resource, Clone, Copy, Debug, PartialEq, Eq)]
pub struct SessionPolicy(u32);
/// Must come from the resolved package/profile, never a client or guest reply.
#[derive(Resource, Clone, Copy)]
pub struct RequestedGrants(u32);
impl RequestedGrants {
    pub fn from_names(names: &[String]) -> Result<Self, String> {
        let mut mask = 0;
        for name in names {
            let bit = match name.as_str() {
                "movement" => 1,
                "read_x" => 2,
                "contact" => 4,
                _ => {
                    return Err(format!(
                        "unknown requested capability {}",
                        name.escape_debug()
                    ));
                }
            };
            if mask & bit != 0 {
                return Err(format!(
                    "duplicate requested capability {}",
                    name.escape_debug()
                ));
            }
            mask |= bit;
        }
        Ok(Self(mask))
    }
    pub fn new(mask: u32) -> Result<Self, Refusal> {
        if mask & !7 != 0 {
            Err(Refusal::Denied)
        } else {
            Ok(Self(mask))
        }
    }
}
impl SessionPolicy {
    pub fn parse(text: &str) -> Result<Self, Refusal> {
        #[derive(serde::Deserialize)]
        #[serde(deny_unknown_fields)]
        struct Fields {
            movement: Option<bool>,
            read_x: Option<bool>,
            contact: Option<bool>,
        }
        let f: Fields = toml::from_str(text).map_err(|_| Refusal::Denied)?;
        Ok(Self(
            u32::from(f.movement.unwrap_or(false))
                | (u32::from(f.read_x.unwrap_or(false)) << 1)
                | (u32::from(f.contact.unwrap_or(false)) << 2),
        ))
    }
    pub fn mask(self) -> u32 {
        self.0
    }
}
#[derive(Clone)]
struct Peer {
    id: Admitted,
    frontier: u64,
    queue: VecDeque<(InputIntent, u64)>,
    history: VecDeque<InputIntent>,
}
#[derive(Clone, Copy, Default)]
struct Player {
    owner: u32,
    generation: u32,
    steps: u32,
    hits: u32,
}
#[derive(Clone, Debug)]
pub struct Settled {
    pub peer: Entity,
    pub player: u64,
    pub sequence: u64,
    pub action: Action,
    pub original_tick: u64,
    pub collected_tick: u64,
    pub refusal: Option<Refusal>,
}
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Prepared {
    pub envelope: Envelope,
    pub record: Record,
    peer: Entity,
    attempt: u64,
    epoch: u64,
    policy_revision: u64,
    body_revision: u64,
}
#[derive(Clone, Copy, Debug)]
pub struct Commit {
    pub player: u64,
    pub epoch: u64,
    pub request: u64,
    pub tick: u64,
    pub direction: i32,
    pub next_x_mm: i32,
    pub steps: u32,
    pub hits: u32,
    pub contact_ack: bool,
    pub revision: u64,
}
#[derive(Resource)]
pub struct Authority {
    admission: Admission,
    peers: HashMap<Entity, Peer>,
    players: HashMap<u64, Player>,
    requested: u32,
    policy: SessionPolicy,
    next_policy: SessionPolicy,
    policy_revision: u64,
    owner: Option<u64>,
    tick: u64,
    position: i32,
    revision: u64,
    request: u64,
    intents: HashMap<u64, i8>,
    pending: Option<Prepared>,
    last_prepared_tick: u64,
}
/// Trusted native policy operation. Preserve the resource and immediate
/// revocation together; additions take effect at the next Collect.
pub fn update_policy(world: &mut World, policy: SessionPolicy) -> Result<(), Refusal> {
    world
        .get_resource_mut::<Authority>()
        .ok_or(Refusal::Denied)?
        .set_policy(policy)?;
    world.insert_resource(policy);
    Ok(())
}

pub fn install(app: &mut App) -> Result<(), String> {
    if app.world().contains_resource::<Authority>() {
        return Err("authority already installed".into());
    }
    let policy = app
        .world()
        .get_resource::<SessionPolicy>()
        .copied()
        .ok_or("explicit session policy required")?;
    let requested = app
        .world()
        .get_resource::<RequestedGrants>()
        .copied()
        .ok_or("resolved package grants required")?;
    let version = app
        .world()
        .get_resource::<crate::shared::networking::ProjectVersion>()
        .ok_or("resolved project identity required")?;
    if version.schema != 1 || version.digest == [0; 32] {
        return Err("invalid resolved project identity".into());
    }
    app.insert_resource(Authority::from_policy(policy, requested));
    edges::install(app);
    Ok(())
}
impl Authority {
    pub fn from_policy(policy: SessionPolicy, requested: RequestedGrants) -> Self {
        let mut value = Self::new(SessionPolicy(policy.0 & requested.0));
        value.requested = requested.0;
        value
    }
    fn new(policy: SessionPolicy) -> Self {
        Self {
            admission: Admission::default(),
            peers: HashMap::new(),
            players: HashMap::new(),
            requested: 7,
            policy,
            next_policy: policy,
            policy_revision: 1,
            owner: None,
            tick: 0,
            position: 0,
            revision: 1,
            request: 0,
            intents: HashMap::new(),
            pending: None,
            last_prepared_tick: 0,
        }
    }
    pub fn admit(
        &mut self,
        peer: Entity,
        client_id: u64,
        data: &[u8; USER_DATA_BYTES],
    ) -> Result<Admitted, Refusal> {
        let authenticated = Admission::default()
            .admit(client_id, data)
            .map_err(|_| Refusal::Authentication)?;
        if self.peers.contains_key(&peer)
            || (self.peers.len() >= MAX_PEERS
                && !self
                    .peers
                    .values()
                    .any(|peer| peer.id.player == authenticated.player))
            || (self.players.len() >= MAX_PEERS
                && !self.players.contains_key(&authenticated.player))
        {
            return Err(Refusal::Limit);
        }
        let id = self
            .admission
            .admit(client_id, data)
            .map_err(|_| Refusal::Authentication)?;
        let old: Vec<_> = self
            .peers
            .iter()
            .filter(|(_, p)| p.id.player == id.player)
            .map(|(e, _)| *e)
            .collect();
        for entity in old {
            self.disconnect(entity);
        }
        // The connection ledger already retired the old attempt; do not remove the new one.
        let slot = self.players.len() as u32 + 1;
        let player = self.players.entry(id.player).or_insert(Player {
            owner: slot,
            ..Player::default()
        });
        player.generation = player.generation.checked_add(1).ok_or(Refusal::Overflow)?;
        self.peers.insert(
            peer,
            Peer {
                id,
                frontier: 0,
                queue: VecDeque::new(),
                history: VecDeque::new(),
            },
        );
        Ok(id)
    }
    fn renew_worker_generation(&mut self) -> Result<(), Refusal> {
        if self
            .players
            .values()
            .any(|player| player.generation == u32::MAX)
        {
            return Err(Refusal::Overflow);
        }
        for player in self.players.values_mut() {
            player.generation += 1;
        }
        self.pending = None;
        Ok(())
    }
    pub fn identity(&self, peer: Entity) -> Option<Admitted> {
        self.peers.get(&peer).map(|p| p.id)
    }
    pub fn frontier(&self, peer: Entity) -> Option<u64> {
        self.peers.get(&peer).map(|p| p.frontier)
    }
    pub fn owner(&self) -> Option<u64> {
        self.owner
    }
    pub fn revision(&self) -> u64 {
        self.revision
    }
    pub fn disconnect(&mut self, peer: Entity) {
        if let Some(p) = self.peers.remove(&peer) {
            self.admission.leave(p.id.player, p.id.attempt);
            self.intents.remove(&p.id.player);
            if self.owner == Some(p.id.player) {
                self.owner = None;
                self.revision = self.revision.saturating_add(1);
            }
            if self.pending.as_ref().is_some_and(|r| r.peer == peer) {
                self.pending = None;
            }
        }
    }
    pub fn set_policy(&mut self, policy: SessionPolicy) -> Result<(), Refusal> {
        let revision = self
            .policy_revision
            .checked_add(1)
            .ok_or(Refusal::Overflow)?;
        self.policy.0 &= policy.0 & self.requested;
        self.next_policy = SessionPolicy(policy.0 & self.requested);
        self.policy_revision = revision;
        self.pending = None;
        Ok(())
    }
    /// Trusted physics sample at Collect, before prepare. Never accept client pose.
    pub fn observe_pose(&mut self, x: i32) -> Result<(), Refusal> {
        if !(-9000..=9000).contains(&x) {
            return Err(Refusal::Window);
        }
        if x != self.position {
            let revision = self.revision.checked_add(1).ok_or(Refusal::Overflow)?;
            self.position = x;
            self.revision = revision;
            self.pending = None;
        }
        Ok(())
    }
    pub fn enqueue(
        &mut self,
        peer: Entity,
        input: InputIntent,
        reliable: bool,
    ) -> Result<(), Refusal> {
        let p = self.peers.get_mut(&peer).ok_or(Refusal::Authentication)?;
        if input.epoch != p.id.generation
            || !self.admission.is_current(p.id.player, p.id.attempt)
            || input.sequence == 0
        {
            return Err(Refusal::Stale);
        }
        if reliable == matches!(input.action, Action::Move(_)) {
            return Err(Refusal::Delivery);
        }
        if let Some(old) = p.history.iter().find(|old| old.sequence == input.sequence) {
            return if old == &input {
                Ok(())
            } else {
                Err(Refusal::ChangedDuplicate)
            };
        }
        if input.sequence <= p.frontier {
            return Err(Refusal::Stale);
        }
        if matches!(input.action,Action::Move(d) if !(-1..=1).contains(&d)) {
            return Err(Refusal::Direction);
        }
        let next = self.tick.checked_add(1).ok_or(Refusal::Overflow)?;
        let max = self.tick.checked_add(16).ok_or(Refusal::Overflow)?;
        if input.target_tick > max {
            return Err(Refusal::Window);
        }
        let due = if input.target_tick <= self.tick {
            if matches!(input.action, Action::Move(_)) {
                return Err(Refusal::Late);
            }
            next
        } else {
            input.target_tick
        };
        if p.queue.len() >= QUEUE {
            return Err(Refusal::Limit);
        }
        if p.history.len() == HISTORY {
            p.history.pop_front();
        }
        p.history.push_back(input);
        p.queue.push_back((input, due));
        Ok(())
    }
    /// Must run after disconnect/revocation processing, once for each consecutive tick.
    pub fn collect(&mut self, tick: u64) -> Result<Vec<Settled>, Refusal> {
        if self.tick.checked_add(1) != Some(tick) {
            return Err(Refusal::Window);
        }
        self.revision
            .checked_add((MAX_PEERS * QUEUE) as u64)
            .ok_or(Refusal::Overflow)?;
        self.tick = tick;
        self.pending = None;
        self.policy = self.next_policy;
        self.intents.clear();
        let mut ready = Vec::new();
        for (entity, p) in &mut self.peers {
            let mut future = VecDeque::new();
            while let Some((input, due)) = p.queue.pop_front() {
                if due <= tick {
                    ready.push((*entity, p.id.player, input, due));
                } else {
                    future.push_back((input, due));
                }
            }
            p.queue = future;
        }
        ready.sort_by_key(|(_, player, input, due)| (*due, *player, input.sequence));
        let mut settled = Vec::new();
        for (entity, player, input, due) in ready {
            let p = self.peers.get_mut(&entity).ok_or(Refusal::Stale)?;
            let mut refusal = None;
            if !self.admission.is_current(player, p.id.attempt)
                || input.epoch != p.id.generation
                || input.sequence <= p.frontier
            {
                refusal = Some(Refusal::Stale);
            } else if due < tick && matches!(input.action, Action::Move(_)) {
                refusal = Some(Refusal::Late);
            } else {
                match input.action {
                    Action::Take => {
                        if self.policy.0 & 1 == 0 {
                            refusal = Some(Refusal::Denied);
                        } else if self.owner.is_some() && self.owner != Some(player) {
                            refusal = Some(Refusal::NotOwner);
                        } else {
                            self.owner = Some(player);
                            self.revision =
                                self.revision.checked_add(1).ok_or(Refusal::Overflow)?;
                        }
                    }
                    Action::Release => {
                        if self.owner != Some(player) {
                            refusal = Some(Refusal::NotOwner);
                        } else {
                            self.owner = None;
                            self.revision =
                                self.revision.checked_add(1).ok_or(Refusal::Overflow)?;
                            self.intents.remove(&player);
                        }
                    }
                    Action::Move(d) => {
                        if self.owner != Some(player) {
                            refusal = Some(Refusal::NotOwner);
                        } else if self.policy.0 & 1 == 0 {
                            refusal = Some(Refusal::Denied);
                        } else {
                            self.intents.insert(player, d);
                        }
                    }
                }
            }
            p.frontier = p.frontier.max(input.sequence);
            settled.push(Settled {
                peer: entity,
                player,
                sequence: input.sequence,
                action: input.action,
                original_tick: input.target_tick,
                collected_tick: tick,
                refusal,
            });
        }
        Ok(settled)
    }
    pub fn prepare(
        &mut self,
        peer: Entity,
        incarnation: u64,
        instance: u64,
        session: u64,
        x: i32,
        contact: bool,
    ) -> Result<Prepared, Refusal> {
        if self.pending.is_some() || self.last_prepared_tick == self.tick {
            return Err(Refusal::Busy);
        }
        let p = self.peers.get(&peer).ok_or(Refusal::Authentication)?;
        if !self.admission.is_current(p.id.player, p.id.attempt)
            || self.tick == 0
            || x != self.position
            || incarnation == 0
            || instance == 0
            || session == 0
        {
            return Err(Refusal::Stale);
        }
        let player = self.players.get(&p.id.player).ok_or(Refusal::Stale)?;
        let generation = player.generation;
        let request = self.request.checked_add(1).ok_or(Refusal::Overflow)?;
        let sequence = u32::try_from(request).map_err(|_| Refusal::Overflow)?;
        if player.steps == u32::MAX || player.hits > player.steps {
            return Err(Refusal::Overflow);
        }
        let mask = self.policy.0;
        let direction = if mask & 1 != 0 && self.owner == Some(p.id.player) {
            i32::from(*self.intents.get(&p.id.player).unwrap_or(&0))
        } else {
            0
        };
        let record = [
            48,
            2,
            player.owner,
            generation,
            sequence,
            mask,
            if mask & 2 != 0 { x as u32 } else { 0 },
            direction as u32,
            u32::from(mask & 4 != 0 && contact),
            player.steps,
            player.hits,
            0,
        ];
        let prepared = Prepared {
            envelope: Envelope {
                incarnation,
                instance,
                owner: player.owner,
                generation,
                request,
                session,
                tick: self.tick,
            },
            record,
            peer,
            attempt: p.id.attempt,
            epoch: p.id.generation,
            policy_revision: self.policy_revision,
            body_revision: self.revision,
        };
        self.request = request;
        self.last_prepared_tick = self.tick;
        self.pending = Some(prepared.clone());
        Ok(prepared)
    }
    /// Validate all reply words and snapshots before changing counters or effects.
    pub fn decide(
        &mut self,
        prepared: &Prepared,
        envelope: Envelope,
        reply: Record,
        now: u64,
        incarnation: u64,
    ) -> Result<Commit, Refusal> {
        let consumes = envelope == prepared.envelope && self.pending.as_ref() == Some(prepared);
        let result = self.validate_decision(prepared, envelope, reply, now, incarnation);
        if consumes {
            self.pending = None;
        }
        let commit = result?;
        let player = self.players.get_mut(&commit.player).ok_or(Refusal::Stale)?;
        player.steps = commit.steps;
        player.hits = commit.hits;
        self.revision = commit.revision;
        Ok(commit)
    }
    fn validate_decision(
        &self,
        prepared: &Prepared,
        envelope: Envelope,
        reply: Record,
        now: u64,
        incarnation: u64,
    ) -> Result<Commit, Refusal> {
        if envelope != prepared.envelope || self.pending.as_ref() != Some(prepared) {
            return Err(Refusal::Stale);
        }
        let p = self.peers.get(&prepared.peer).ok_or(Refusal::Stale)?;
        if now != self.tick
            || prepared.envelope.tick != now
            || incarnation != prepared.envelope.incarnation
        {
            return Err(Refusal::Expired);
        }
        if !self.admission.is_current(p.id.player, prepared.attempt)
            || p.id.attempt != prepared.attempt
            || p.id.generation != prepared.epoch
            || self
                .players
                .get(&p.id.player)
                .is_none_or(|player| player.generation != prepared.envelope.generation)
            || prepared.policy_revision != self.policy_revision
            || prepared.body_revision != self.revision
        {
            return Err(Refusal::Stale);
        }
        let r = prepared.record;
        let player = self.players.get(&p.id.player).ok_or(Refusal::Stale)?;
        if player.steps != r[9]
            || player.hits != r[10]
            || (r[7] != 0 && self.owner != Some(p.id.player))
        {
            return Err(Refusal::Stale);
        }
        let steps = r[9].checked_add(1).ok_or(Refusal::Overflow)?;
        let hits = r[10].checked_add(r[8]).ok_or(Refusal::Overflow)?;
        let expected = [
            48, 2, r[2], r[3], r[4], r[5], r[7], r[6], steps, hits, r[8], 0,
        ];
        // Motion/identity and counters are validated as one staged host plan.
        if reply[..8] != expected[..8] || reply[11] != 0 || reply[8..11] != expected[8..11] {
            return Err(Refusal::Reply);
        }
        let revision = self.revision.checked_add(1).ok_or(Refusal::Overflow)?;
        let direction = reply[6] as i32;
        let next_x_mm = self
            .position
            .saturating_add(direction * 10)
            .clamp(-9000, 9000);
        let commit = Commit {
            player: p.id.player,
            epoch: p.id.generation,
            request: prepared.envelope.request,
            tick: now,
            direction,
            next_x_mm,
            steps,
            hits,
            contact_ack: reply[10] != 0,
            revision,
        };

        Ok(commit)
    }
}
/// Native result of comparing the authenticated peer's schema/content identity
/// with the server's independently derived identity. Never deserialize this as
/// a grant. The expected digest covers the selected content, schema and tick
/// contract, independently derived by the host. Networking must obtain the claim through that peer's handshake.
#[derive(Component)]
#[component(immutable)]
pub struct ProtocolApproval {
    attempt: u64,
}
impl ProtocolApproval {
    pub fn compare(
        attempt: u64,
        received_schema: u32,
        received: [u8; 32],
        expected: [u8; 32],
    ) -> Result<Self, Refusal> {
        if attempt == 0 || received_schema != 1 || received == [0; 32] || received != expected {
            return Err(Refusal::Authentication);
        }
        Ok(Self { attempt })
    }
}
