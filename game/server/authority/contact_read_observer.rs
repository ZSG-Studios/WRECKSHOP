//! Passive result of the native contact-input gate and its actual guest exchange.
//! The ABI has no guest-invoked read/status call; this event never claims one.
use super::{Commit, Prepared, contact_denial_policy::ContactDenialScope};
use std::io::Write;
use crate::{runtime::bindings::{Record, live::Envelope}, server::live::LaneSample};

pub(super) struct ContactReadObservation {
    scope: ContactDenialScope,
    prepared: Prepared,
    begin_tick: u64,
    body_id: u64,
    player: u64,
}
impl ContactReadObservation {
    pub(super) fn prepared(scope: ContactDenialScope, prepared: &Prepared, sample: LaneSample, body_id: u64, player: u64, queued_original_begin: bool) -> Option<Self> {
        let allowed = prepared.record[5] & 4 != 0;
        if !sample.began || sample.tick.checked_add(1) != Some(prepared.envelope.tick) || body_id == 0 || player == 0
            || prepared.record[8] != u32::from(allowed) || allowed && !queued_original_begin {
            return None;
        }
        Some(Self { scope, prepared: prepared.clone(), begin_tick: sample.tick, body_id, player })
    }
    pub(super) fn validated(self, prepared: &Prepared, envelope: Envelope, reply: Record, commit: &Commit, worker_pid: u32) {
        // Every comparison uses this original owned preparation, never a search
        // by payload, role, tick or the current worker alone. Failure loses only
        // observation availability; the ordinary validated effect is unchanged.
        if self.prepared != *prepared || envelope != prepared.envelope || worker_pid == 0
            || commit.request != envelope.request || commit.tick != envelope.tick || commit.epoch != prepared.epoch
            || commit.player != self.player || reply[5] != prepared.record[5] || reply[10] != prepared.record[8]
            || commit.contact_ack != (reply[10] != 0) {
            return;
        }
        let event = serde_json::json!({
            "schemaVersion": 1, "kind": "nativeContactProjection",
            "provenance": "native-input-gate-and-validated-guest-response",
            "run": self.scope.run, "session": self.scope.session, "hostProcess": self.scope.host,
            "beginTick": self.begin_tick, "bodyId": self.body_id, "tick": envelope.tick,
            "requestId": envelope.request, "incarnation": envelope.incarnation, "instance": envelope.instance,
            "workerSession": envelope.session, "workerPid": worker_pid, "peer": prepared.peer.to_bits(),
            "player": self.player, "epoch": prepared.epoch, "owner": envelope.owner, "generation": envelope.generation,
            "effectiveMask": prepared.record[5], "requestContact": prepared.record[8], "contactAck": reply[10],
            "outcome": if prepared.record[5] & 4 == 0 { "denied" } else { "granted" }
        });
        let _ = writeln!(std::io::stdout().lock(), "contact_read_result_v1 {event}");
    }
}