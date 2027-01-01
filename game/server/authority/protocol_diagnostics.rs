//! Host-local diagnostic associations, never credentials or admission decisions.
use bevy::prelude::Resource;
use std::sync::{Arc, Mutex};

#[derive(Resource, Clone, Default)]
pub(in crate::server) struct IssuedAttempts(Arc<Mutex<Vec<Issued>>>);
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
        if attempt == 0
            || !(1..=2).contains(&player)
            || !(1..=4).contains(&ordinal)
            || !valid_id(id)
        {
            return false;
        }
        let Ok(mut rows) = self.0.lock() else {
            return false;
        };
        if rows.len() >= 8
            || rows.iter().any(|row| {
                row.attempt == attempt
                    || row.evidence_id == id
                    || (row.player == player && row.ordinal == ordinal)
            })
        {
            return false;
        }
        rows.push(Issued {
            attempt,
            player,
            ordinal,
            evidence_id: id.to_owned(),
            refused: false,
        });
        true
    }
    // No waits or filesystem access in the authority schedule. Contention is unavailable evidence.
    pub(super) fn refuse(&self, attempt: u64, player: u64) -> Option<String> {
        let mut rows = self.0.try_lock().ok()?;
        let row = rows
            .iter_mut()
            .find(|row| row.attempt == attempt && row.player == player && !row.refused)?;
        row.refused = true;
        Some(row.evidence_id.clone())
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
