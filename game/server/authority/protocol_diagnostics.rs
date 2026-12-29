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
        && expected_schema == 1
        && schema != 0
        && expected != [0; 32]
        && observed != [0; 32]
        && (schema != expected_schema || observed != expected)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn protocol_diagnostic_association_is_exact_and_once() {
        let ledger = IssuedAttempts::default();
        assert!(ledger.record(11, 2, 1, "public-candidate"));
        assert_eq!(ledger.refuse(12, 2), None);
        assert_eq!(ledger.refuse(11, 1), None);
        assert_eq!(ledger.refuse(11, 2).as_deref(), Some("public-candidate"));
        assert_eq!(ledger.refuse(11, 2), None);
    }
    #[test]
    fn protocol_diagnostic_rejects_duplicate_and_invalid_bindings() {
        let ledger = IssuedAttempts::default();
        assert!(!ledger.record(0, 2, 1, "ok"));
        assert!(!ledger.record(1, 2, 1, "../private"));
        assert!(!ledger.record(1, 3, 1, "ok"));
        assert!(ledger.record(1, 2, 1, "one"));
        assert!(!ledger.record(1, 1, 1, "two"));
        assert!(!ledger.record(2, 2, 1, "two"));
        assert!(!ledger.record(2, 1, 1, "one"));
    }
    #[test]
    fn protocol_diagnostic_keeps_eight_attempt_bound() {
        let ledger = IssuedAttempts::default();
        for player in 1..=2 {
            for ordinal in 1..=4 {
                assert!(ledger.record(
                    player * 10 + u64::from(ordinal),
                    player,
                    ordinal,
                    &format!("id-{player}-{ordinal}")
                ));
            }
        }
        assert!(!ledger.record(99, 1, 1, "ninth"));
    }
    #[test]
    fn protocol_diagnostic_requires_authenticated_pre_join_mismatch() {
        assert!(observed_mismatch(true, true, 1, 2, [1; 32], [2; 32]));
        assert!(observed_mismatch(true, true, 1, 1, [1; 32], [2; 32]));
        assert!(!observed_mismatch(false, true, 1, 2, [1; 32], [2; 32]));
        assert!(!observed_mismatch(true, false, 1, 2, [1; 32], [2; 32]));
        assert!(!observed_mismatch(true, true, 1, 1, [1; 32], [1; 32]));
        assert!(!observed_mismatch(true, true, 1, 0, [1; 32], [2; 32]));
        assert!(!observed_mismatch(true, true, 1, 2, [1; 32], [0; 32]));
    }
    #[test]
    fn protocol_diagnostic_does_not_wait_for_issuer_lock() {
        let ledger = IssuedAttempts::default();
        assert!(ledger.record(1, 2, 1, "candidate"));
        let _held = ledger.0.lock().unwrap();
        assert_eq!(ledger.refuse(1, 2), None);
    }
}
