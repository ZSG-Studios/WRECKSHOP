//! Passive native timeout diagnostics only; no connection or authority actions.
use super::Authority;
use crate::shared::networking::connection::Admitted;
use bevy::prelude::*;
use lightyear::{
    netcode::server_plugin::{ConnectionTiming, LeaveObserved, TimeoutObserved, TimingStamp},
    prelude::server::NetcodeServer,
};
use std::collections::VecDeque;

#[derive(Clone, Copy)]
pub(super) struct TimeoutProof {
    peer: Entity,
    admitted: Admitted,
    pub(super) timeout_seconds: u32,
    pub(super) idle_milliseconds: Option<u64>,
}
#[derive(Resource, Default)]
pub(super) struct PeerTiming {
    previous: Option<(Entity, TimingStamp)>,
    pending: VecDeque<TimeoutProof>,
    left: VecDeque<(Entity, Admitted)>,
    unavailable: bool,
    predecessor: Option<TimingStamp>,
    clock: ClockWindow,
}
impl PeerTiming {
    fn invalidate(&mut self) {
        self.pending.clear();
        self.unavailable = true;
        self.clock.current = None;
        self.clock.pending_gap = true;
    }
    fn begin_batch(&mut self, linked_and_lossless: bool) {
        if !linked_and_lossless {
            self.invalidate();
        } else {
            self.unavailable = false;
        }
    }
    fn event(&mut self, event: &TimeoutObserved, admitted: Admitted, native_now: f64) {
        if self.unavailable {
            return;
        }
        let Some(sample) = event.timing.as_ref() else {
            return;
        };
        if sample.entity != event.entity
            || sample.now_seconds != native_now
            || !valid_timeout(sample)
        {
            return;
        }
        if self.pending.len() == super::MAX_PEERS
            || self.pending.iter().any(|proof| proof.peer == event.entity)
        {
            self.invalidate();
            return;
        }
        self.pending.push_back(TimeoutProof {
            peer: event.entity,
            admitted,
            timeout_seconds: sample.timeout_seconds as u32,
            idle_milliseconds: native_idle_millis(sample.now_seconds, sample.last_receive_seconds),
        });
    }
    #[cfg(test)]
    pub(super) fn observe_timeout_for_test(
        &mut self,
        event: &TimeoutObserved,
        admitted: Admitted,
        native_now: f64,
    ) {
        self.event(event, admitted, native_now);
    }

    pub(super) fn take(&mut self, peer: Entity, admitted: Admitted) -> Option<TimeoutProof> {
        if self.unavailable {
            return None;
        }
        let index = self.pending.iter().position(|proof| proof.peer == peer)?;
        let proof = self.pending.remove(index)?;
        (proof.admitted == admitted).then_some(proof)
    }
    /// A netcode batch lives for one update, which may have no fixed tick. A
    /// record stays until `take_leave` or until its join is gone.
    fn keep_leaves(
        &mut self,
        observed: &[LeaveObserved],
        identity: impl Fn(Entity) -> Option<Admitted>,
    ) {
        self.left
            .retain(|(peer, admitted)| identity(*peer) == Some(*admitted));
        for leave in observed {
            if let Some(admitted) = identity(leave.entity) {
                self.leave(leave.entity, leave.client_id, admitted);
            }
        }
    }
    /// The netcode server saw this connection's own disconnect packet. A full
    /// queue drops the record, so that retirement stays `unknown`.
    pub(super) fn leave(&mut self, peer: Entity, client_id: u64, admitted: Admitted) {
        if admitted.attempt == client_id
            && self.left.len() < super::MAX_PEERS
            && !self.left.contains(&(peer, admitted))
        {
            self.left.push_back((peer, admitted));
        }
    }
    pub(super) fn take_leave(&mut self, peer: Entity, admitted: Admitted) -> bool {
        let row = (peer, admitted);
        let Some(index) = self.left.iter().position(|left| *left == row) else {
            return false;
        };
        self.left.remove(index).is_some()
    }
}

/// Runs after native receive, before authority lifecycle consumers. The native
/// entity may already be despawned; existing Authority still owns the old join.
pub(super) fn capture(
    servers: Query<(Entity, &NetcodeServer)>,
    authority: Res<Authority>,
    mut timing: ResMut<PeerTiming>,
) {
    let Ok((server, netcode)) = servers.single() else {
        timing.previous = None;
        timing.invalidate();
        return;
    };
    let Some(batch) = netcode.timeout_observations() else {
        timing.previous = None;
        timing.invalidate();
        return;
    };
    let linked = timing
        .previous
        .as_ref()
        .is_some_and(|(old_server, previous)| {
            *old_server == server && batch.stamp.follows(previous)
        });
    timing.clock.observe(server, linked && batch.dropped == 0);
    timing.predecessor = timing.previous.as_ref().map(|(_, stamp)| stamp.clone());
    timing.begin_batch(linked && batch.dropped == 0);
    timing.previous = Some((server, batch.stamp.clone()));
    // A received disconnect packet stays proof across a clock gap, so these are
    // read even when the timeout observations are unavailable.
    timing.keep_leaves(batch.leaves, |peer| authority.identity(peer));
    if timing.unavailable {
        return;
    }
    // Retain only still-current old identities; no unknown or retired entries grow.
    timing
        .pending
        .retain(|proof| authority.identity(proof.peer) == Some(proof.admitted));
    for event in batch.events {
        if let Some(admitted) = authority.identity(event.entity) {
            timing.event(event, admitted, batch.stamp.native_seconds);
        }
    }
}

fn valid_timeout(sample: &ConnectionTiming) -> bool {
    sample.timeout_seconds > 0
        && sample.now_seconds.is_finite()
        && sample.last_receive_seconds.is_finite()
        && sample.last_receive_seconds >= 0.0
        && sample.last_receive_seconds <= sample.now_seconds
        && sample.deadline_seconds.is_finite()
        && sample.deadline_seconds
            == sample.last_receive_seconds + f64::from(sample.timeout_seconds)
        && sample.deadline_seconds > sample.last_receive_seconds
        && sample.deadline_seconds < sample.now_seconds
}
fn native_idle_millis(now: f64, last: f64) -> Option<u64> {
    fn parts(value: f64) -> Option<(u128, i32)> {
        if !value.is_finite() || value < 0.0 {
            return None;
        }
        let bits = value.to_bits();
        let exponent = ((bits >> 52) & 0x7ff) as i32;
        let fraction = u128::from(bits & ((1_u64 << 52) - 1));
        Some(if exponent == 0 {
            (fraction, -1074)
        } else {
            (fraction | (1_u128 << 52), exponent - 1023 - 52)
        })
    }
    fn scale(value: u128, shift: i32) -> Option<u128> {
        if value == 0 {
            return Some(0);
        }
        value.checked_mul(1_u128.checked_shl(u32::try_from(shift).ok()?)?)
    }
    if now < last {
        return None;
    }
    let (a, ae) = parts(now)?;
    let (b, be) = parts(last)?;
    // Zero has no meaningful exponent; avoid a false unsupported scale for zero.
    let exponent = match (a == 0, b == 0) {
        (true, false) => be,
        (false, true) => ae,
        _ => ae.min(be),
    };
    let difference = scale(a, ae - exponent)?.checked_sub(scale(b, be - exponent)?)?;
    if difference == 0 {
        return Some(0);
    }
    let scaled = difference.checked_mul(1000)?;
    let millis = if exponent >= 0 {
        scale(scaled, exponent)?
    } else {
        scaled.checked_div(1_u128.checked_shl(u32::try_from(-exponent).ok()?)?)?
    };
    u64::try_from(millis).ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    fn id() -> Admitted {
        Admitted {
            player: 1,
            attempt: 1,
            generation: 1,
            replaced_attempt: None,
        }
    }
    fn sample() -> ConnectionTiming {
        ConnectionTiming {
            entity: Entity::PLACEHOLDER,
            now_seconds: 12.0,
            last_receive_seconds: 1.0,
            timeout_seconds: 10,
            deadline_seconds: 11.0,
        }
    }
    fn event() -> TimeoutObserved {
        TimeoutObserved {
            entity: Entity::PLACEHOLDER,
            timing: Some(sample()),
        }
    }
    fn cache() -> PeerTiming {
        let mut cache = PeerTiming::default();
        cache.begin_batch(true);
        cache
    }
    include!("cases/peer_timing/exact_idle_ten_seconds.rs");
    include!("cases/peer_timing/predecessor_idle_does_not_round_up.rs");
    include!("cases/peer_timing/invalid_idle_is_missing.rs");
    include!("cases/peer_timing/native_equality_does_not_prove_timeout.rs");
    include!("cases/peer_timing/disabled_timer_is_unavailable.rs");
    include!("cases/peer_timing/rewritten_deadline_is_refused.rs");
    include!("cases/peer_timing/wrong_peer_is_refused.rs");
    include!("cases/peer_timing/wrong_old_generation_is_refused.rs");
    include!("cases/peer_timing/batch_loss_discards_pending.rs");
    include!("cases/peer_timing/pending_bound_is_fail_closed.rs");
    include!("cases/peer_timing/timeout_is_consumed_once.rs");
    include!("cases/peer_timing/duplicate_event_discards_pending.rs");
    include!("cases/peer_timing/leave_record_is_bound_to_its_join.rs");
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(in crate::server) struct NativeClock {
    pub instance: u64,
    pub epoch: u64,
}
#[derive(Clone, Copy, Debug)]
pub(in crate::server) struct NativeReading {
    pub clock: NativeClock,
    pub last_receive: u64,
    pub deadline: u64,
    pub point: u64,
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(in crate::server) struct NativeJoin {
    pub old_peer: u64,
    pub old_epoch: u64,
    pub new_peer: u64,
    pub new_epoch: u64,
    pub player: u64,
}
#[derive(Default)]
struct ClockWindow {
    root: Option<Entity>,
    instance: u64,
    epoch: u64,
    current: Option<NativeClock>,
    exhausted: bool,
    pending_gap: bool,
}
impl ClockWindow {
    fn observe(&mut self, server: Entity, linked: bool) {
        self.current = None;
        if self.exhausted {
            return;
        }
        let linked = linked && !self.pending_gap;
        self.pending_gap = false;
        if self.root != Some(server) {
            let Some(instance) = self.instance.checked_add(1) else {
                self.exhausted = true;
                return;
            };
            self.root = Some(server);
            self.instance = instance;
            self.epoch = 1;
            return;
        }
        if !linked {
            let Some(epoch) = self.epoch.checked_add(1) else {
                self.exhausted = true;
                return;
            };
            self.epoch = epoch;
            return;
        }
        if self.instance != 0 && self.epoch != 0 {
            self.current = Some(NativeClock {
                instance: self.instance,
                epoch: self.epoch,
            });
        }
    }
}
fn checked_reading(sample: &ConnectionTiming, clock: NativeClock) -> Option<NativeReading> {
    if sample.timeout_seconds <= 0
        || !sample.now_seconds.is_finite()
        || sample.now_seconds.is_sign_negative()
        || !sample.last_receive_seconds.is_finite()
        || sample.last_receive_seconds.is_sign_negative()
        || sample.last_receive_seconds > sample.now_seconds
        || !sample.deadline_seconds.is_finite()
        || sample.deadline_seconds <= sample.last_receive_seconds
        || sample.deadline_seconds
            != sample.last_receive_seconds + f64::from(sample.timeout_seconds)
        || clock.instance == 0
        || clock.epoch == 0
    {
        return None;
    }
    Some(NativeReading {
        clock,
        last_receive: sample.last_receive_seconds.to_bits(),
        deadline: sample.deadline_seconds.to_bits(),
        point: sample.now_seconds.to_bits(),
    })
}
fn same_real_pair(current: &Time<Real>, recorded: &Time<Real>) -> bool {
    current.last_update().is_some()
        && current.last_update() == recorded.last_update()
        && current.first_update() == recorded.first_update()
}
fn same_real(current: &Time<Real>, stamp: &TimingStamp) -> bool {
    stamp
        .real
        .as_ref()
        .is_some_and(|recorded| same_real_pair(current, recorded))
}
impl PeerTiming {
    pub(super) fn direct(
        &self,
        servers: &Query<(Entity, &NetcodeServer)>,
        real: &Time<Real>,
        peer: Entity,
    ) -> Option<NativeReading> {
        if self.unavailable {
            return None;
        }
        let clock = self.clock.current?;
        let (server, netcode) = servers.single().ok()?;
        let (baseline_server, baseline) = self.previous.as_ref()?;
        if server != *baseline_server {
            return None;
        }
        let (sample, stamp) = netcode.connection_timing(peer)?;
        if sample.entity != peer
            || stamp.update != baseline.update
            || stamp.native_seconds != sample.now_seconds
            || !stamp.follows(self.predecessor.as_ref()?)
            || !same_real(real, stamp)
        {
            return None;
        }
        checked_reading(&sample, clock)
    }
}
#[cfg(test)]
mod native_tests {
    use super::*;
    fn active() -> ConnectionTiming {
        ConnectionTiming {
            entity: Entity::PLACEHOLDER,
            now_seconds: 2.0,
            last_receive_seconds: 1.0,
            timeout_seconds: 10,
            deadline_seconds: 11.0,
        }
    }
    fn clock() -> NativeClock {
        NativeClock {
            instance: 1,
            epoch: 1,
        }
    }
    include!("cases/peer_timing/direct_snapshot_bits_are_exact.rs");
    include!("cases/peer_timing/disabled_snapshot_is_unavailable.rs");
    include!("cases/peer_timing/same_update_checks_current_real_stamp.rs");
    include!("cases/peer_timing/native_clock_epoch_changes_after_gap.rs");
    include!("cases/peer_timing/retirement_and_admission_points_remain_distinct.rs");
    include!("cases/peer_timing/missing_admission_has_no_fallback.rs");
    include!("cases/peer_timing/deadline_equality_is_not_before.rs");
    include!("cases/peer_timing/changed_endpoint_is_not_reconstructed.rs");
}
#[derive(Default)]
pub(in crate::server) struct NativeRefs {
    rows: VecDeque<(NativeJoin, u64)>,
}
impl NativeRefs {
    pub(in crate::server) fn record(&mut self, join: NativeJoin, sequence: u64) {
        if sequence == 0
            || self.rows.len() >= super::MAX_PEERS
            || self.rows.iter().any(|(key, _)| *key == join)
        {
            self.rows.clear();
            return;
        }
        self.rows.push_back((join, sequence));
    }
    pub(in crate::server) fn take(&mut self, join: Option<NativeJoin>) -> Option<u64> {
        let join = join?;
        let index = self.rows.iter().position(|(key, _)| *key == join)?;
        Some(self.rows.remove(index)?.1)
    }
}
