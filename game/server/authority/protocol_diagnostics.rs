//! Host-local diagnostic associations, never credentials or admission decisions.
use bevy::prelude::Resource;
use std::sync::{
    Arc, Mutex, OnceLock,
    atomic::{AtomicUsize, Ordering},
};

#[derive(Resource, Clone, Default)]
pub(in crate::server) struct IssuedAttempts(
    Arc<Mutex<Vec<Issued>>>,
    Arc<OnceLock<DeliveryQueue>>,
);

const MAX_DELIVERY_ROWS: usize = 64;
const MAX_UNBOUND_ROWS: usize = 24;

#[derive(Clone)]
pub(in crate::server) struct DeliveryBinding {
    pub(in crate::server) evidence_id: String,
    pub(in crate::server) native_attempt: u64,
    pub(in crate::server) player: u64,
    pub(in crate::server) ordinal: u32,
}

impl DeliveryBinding {
    fn is_public(&self) -> bool {
        self.evidence_id.strip_prefix("issue-").is_some_and(|suffix| {
            suffix.len() == 32
                && suffix.bytes().all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
        })
    }
}

#[derive(Clone, Copy)]
pub(in crate::server) enum DeliveryPhase {
    IssuerRecorded,
    IssuerRejected,
    IssuerUnavailable,
    AuthenticatedMismatchPrejoin,
    AuthenticationRefused,
    AlreadyParticipating,
    NotAMismatch,
    VersionUnavailable,
    LookupMatched,
    LookupMissingOrConsumed,
    LookupUnavailable,
    FactConstructed,
    ConstructionUnavailable,
    FactQueued,
    FactNotQueued,
}

#[derive(Clone)]
pub(in crate::server) struct DeliveryRow {
    pub(in crate::server) phase: DeliveryPhase,
    pub(in crate::server) binding: Option<DeliveryBinding>,
    pub(in crate::server) tick: Option<u64>,
}

#[derive(Default)]
struct DeliveryRows {
    rows: Vec<DeliveryRow>,
    unbound: usize,
}

#[derive(Default)]
struct DeliveryQueue {
    rows: Mutex<DeliveryRows>,
    dropped: AtomicUsize,
}

pub(super) enum RefusalLookup {
    Matched(DeliveryBinding),
    MissingOrConsumed,
    Unavailable,
}

#[derive(Clone, Copy)]
enum RecordOutcome {
    Recorded,
    Rejected,
    Unavailable,
}
struct Issued {
    attempt: u64,
    player: u64,
    ordinal: u32,
    evidence_id: String,
    refused: bool,
}
pub(super) fn valid_id(id: &str) -> bool {
    !id.is_empty()
        && id.len() <= 96
        && id.as_bytes()[0].is_ascii_alphanumeric()
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
}
impl IssuedAttempts {
    pub(super) fn record(&self, attempt: u64, player: u64, ordinal: u32, id: &str) -> bool {
        let outcome = self.record_inner(attempt, player, ordinal, id);
        if self.1.get().is_some() {
            match outcome {
                RecordOutcome::Recorded => self.observe(
                    DeliveryPhase::IssuerRecorded,
                    Some(&DeliveryBinding {
                        evidence_id: id.to_owned(),
                        native_attempt: attempt,
                        player,
                        ordinal,
                    }),
                    None,
                ),
                RecordOutcome::Rejected => self.observe(DeliveryPhase::IssuerRejected, None, None),
                RecordOutcome::Unavailable => {
                    self.observe(DeliveryPhase::IssuerUnavailable, None, None);
                }
            }
        }
        matches!(outcome, RecordOutcome::Recorded)
    }

    fn record_inner(&self, attempt: u64, player: u64, ordinal: u32, id: &str) -> RecordOutcome {
        if attempt == 0
            || !(1..=2).contains(&player)
            || !(1..=4).contains(&ordinal)
            || !valid_id(id)
        {
            return RecordOutcome::Rejected;
        }
        let Ok(mut rows) = self.0.lock() else {
            return RecordOutcome::Unavailable;
        };
        if rows.len() >= 8
            || rows.iter().any(|row| {
                row.attempt == attempt
                    || row.evidence_id == id
                    || (row.player == player && row.ordinal == ordinal)
            })
        {
            return RecordOutcome::Rejected;
        }
        rows.push(Issued {
            attempt,
            player,
            ordinal,
            evidence_id: id.to_owned(),
            refused: false,
        });
        RecordOutcome::Recorded
    }

    // No waits or filesystem access in the authority schedule. Contention is unavailable evidence.
    pub(super) fn refuse_observed(&self, attempt: u64, player: u64) -> RefusalLookup {
        let Ok(mut rows) = self.0.try_lock() else {
            return RefusalLookup::Unavailable;
        };
        let Some(row) = rows
            .iter_mut()
            .find(|row| row.attempt == attempt && row.player == player && !row.refused)
        else {
            return RefusalLookup::MissingOrConsumed;
        };
        row.refused = true;
        RefusalLookup::Matched(DeliveryBinding {
            evidence_id: row.evidence_id.clone(),
            native_attempt: row.attempt,
            player: row.player,
            ordinal: row.ordinal,
        })
    }

    #[cfg(test)]
    pub(super) fn refuse(&self, attempt: u64, player: u64) -> Option<String> {
        match self.refuse_observed(attempt, player) {
            RefusalLookup::Matched(binding) => Some(binding.evidence_id),
            _ => None,
        }
    }

    /// The capture owner enables this for the selected Protocol run before issuance.
    pub(in crate::server) fn enable_delivery(&self) -> bool {
        self.1.set(DeliveryQueue::default()).is_ok()
    }

    /// The capture owner reads after both producers quiesce.
    pub(in crate::server) fn delivery_snapshot(&self) -> Option<(Vec<DeliveryRow>, usize)> {
        let queue = self.1.get()?;
        let rows = queue.rows.try_lock().ok()?;
        Some((rows.rows.clone(), queue.dropped.load(Ordering::Relaxed)))
    }

    pub(super) fn observe(
        &self,
        phase: DeliveryPhase,
        binding: Option<&DeliveryBinding>,
        tick: Option<u64>,
    ) {
        let Some(queue) = self.1.get() else {
            return;
        };
        let binding = binding.filter(|binding| binding.is_public());
        let Ok(mut rows) = queue.rows.try_lock() else {
            queue.note_drop();
            return;
        };
        if rows.rows.len() == MAX_DELIVERY_ROWS
            || (binding.is_none() && rows.unbound == MAX_UNBOUND_ROWS)
        {
            queue.note_drop();
            return;
        }
        if binding.is_none() {
            rows.unbound += 1;
        }
        rows.rows.push(DeliveryRow {
            phase,
            binding: binding.cloned(),
            tick,
        });
    }
}

impl DeliveryQueue {
    fn note_drop(&self) {
        let _ = self.dropped.fetch_update(Ordering::Relaxed, Ordering::Relaxed, |count| {
            Some(count.saturating_add(1))
        });
    }
}
pub(super) fn observed_mismatch(
    authenticated: bool,
    pre_join: bool,
    expected_schema: u32,
    schema: u32,
    expected: [u8; 32],
    observed: [u8; 32],
) -> bool {
    authenticated
        && pre_join
        // Any installed schema: `install` pins an ordinary Host to 1 and a trial Host to its own.
        && expected_schema != 0
        && schema != 0
        && expected != [0; 32]
        && observed != [0; 32]
        && (schema != expected_schema || observed != expected)
}

#[cfg(test)]
mod tests {
    use super::*;
    include!("cases/protocol_diagnostics/protocol_diagnostic_association_is_exact_and_once.rs");
    include!("cases/protocol_diagnostics/protocol_diagnostic_rejects_duplicate_and_invalid_bindings.rs");
    include!("cases/protocol_diagnostics/protocol_diagnostic_keeps_eight_attempt_bound.rs");
    include!("cases/protocol_diagnostics/protocol_diagnostic_requires_authenticated_pre_join_mismatch.rs");
    include!("cases/protocol_diagnostics/protocol_diagnostic_does_not_wait_for_issuer_lock.rs");
    include!("cases/protocol_diagnostics/protocol_diagnostic_covers_each_hosts_installed_schema.rs");
}
