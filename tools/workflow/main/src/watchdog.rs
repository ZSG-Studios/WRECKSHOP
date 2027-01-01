//! Wire schema 1 for Codex watch-issues (one JSON request on stdin).
//!
//! Request keys: schema, entry, current, changes.
//! Pointer: issue, owner, assignment, revision, identity. The revision is the
//! uppercase SHA-256 reported by workspace::watch_inputs.
//! Entry: pointer, held, active (optional, defaults false), signals, pending.
//! Signals: missing_pickup and missing_proof. Pending is null or a Transfer.
//! Transfer: source, destination, authorization (verified MAIN receipt token).
//! Event: identity and change. Change has kind and data. The Change enum names
//! below are snake_case on the wire. Data is the variant's named fields, or
//! the pointer/transfer itself for single-value variants.
//! Response: schema, revision, closed, sync_index, sync_archive, delta.
//! Delta has action and optional data, using snake_case variant names. A sync
//! returns the replacement Entry. Conflict and unchanged omit data.

use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;

/// A selector binds the operational pointer as well as its canonical revision.
#[derive(Clone, Copy, Debug, Eq, Ord, PartialEq, PartialOrd, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Pointer<'a> {
    pub issue: &'a str,
    pub owner: &'a str,
    pub assignment: &'a str,
    pub revision: &'a str,
    pub identity: &'a str,
}

impl Pointer<'_> {
    fn valid(self) -> bool {
        self.issue.strip_prefix("WS-").is_some_and(|id| {
            id.len() == 3 && id.bytes().all(|byte| byte.is_ascii_digit())
        }) && [self.owner, self.assignment, self.revision, self.identity]
            .iter()
            .all(|field| !field.trim().is_empty())
    }
}

/// Records already verified by the caller against the MAIN release and source.
#[derive(Clone, Copy, Debug, Eq, Ord, PartialEq, PartialOrd, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Transfer<'a> {
    #[serde(borrow)]
    pub source: Pointer<'a>,
    #[serde(borrow)]
    pub destination: Pointer<'a>,
    pub authorization: &'a str,
}

#[derive(Clone, Copy, Debug, Default, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Signals {
    pub missing_pickup: bool,
    pub missing_proof: bool,
}

/// The existing operational entry, with no issue facts or document contents.
#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Entry<'a> {
    #[serde(borrow)]
    pub pointer: Pointer<'a>,
    pub held: bool,
    #[serde(default)]
    pub active: bool,
    pub signals: Signals,
    #[serde(borrow)]
    pub pending: Option<Transfer<'a>>,
}

#[derive(Clone, Copy, Debug, Eq, Ord, PartialEq, PartialOrd, Serialize, Deserialize)]
#[serde(tag = "kind", content = "data", rename_all = "snake_case", deny_unknown_fields)]
pub enum Change<'a> {
    Authorized(#[serde(borrow)] Transfer<'a>),
    Pickup { #[serde(borrow)] transfer: Transfer<'a>, observed: Pointer<'a>, receipt: &'a str },
    Refresh { #[serde(borrow)] source: Pointer<'a>, current: Pointer<'a> },
    VerifiedClosed { #[serde(borrow)] current: Pointer<'a>, receipt: &'a str },
    MissingPickup(#[serde(borrow)] Pointer<'a>),
    PickupReceived { #[serde(borrow)] current: Pointer<'a>, receipt: &'a str },
    MissingProof(#[serde(borrow)] Pointer<'a>),
    ProofReceived { #[serde(borrow)] current: Pointer<'a>, receipt: &'a str },
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Event<'a> {
    pub identity: &'a str,
    #[serde(borrow)]
    pub change: Change<'a>,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq, Serialize)]
#[serde(tag = "action", content = "data", rename_all = "snake_case")]
pub enum Delta<'a> {
    Unchanged,
    Sync(Entry<'a>),
    Transfer { unload: Pointer<'a>, destination: Entry<'a>, receipt: &'a str },
    Closed { unload: Pointer<'a>, receipt: &'a str },
    Conflict,
}

/// Resolve changes for one existing entry. The caller supplies the exact
/// current canonical pointer and verified evidence, and applies a single delta.
/// An opaque revision is compared for equality and never sorted for freshness.
/// A transfer pickup must already be causally bound to its prior authorization.
/// When lifting a hold, the caller can supply the original pickup again.
fn reconcile_with_closure_readiness<'a>(
    entry: Entry<'a>,
    current: Pointer<'a>,
    changes: &[Event<'a>],
    closure_ready: bool,
) -> Delta<'a> {
    if !entry.pointer.valid() || !current.valid() || entry.pointer.issue != current.issue {
        return Delta::Conflict;
    }

    let mut seen = BTreeMap::new();
    for event in changes {
        if event.identity.trim().is_empty() {
            return Delta::Conflict;
        }
        if let Some(previous) = seen.insert(event.identity, event.change) {
            if previous != event.change {
                return Delta::Conflict;
            }
        }
    }
    let changes: BTreeSet<_> = seen.into_values().collect();
    let blocked = entry.held || entry.active;

    let mut closures = changes.iter().filter_map(|change| match *change {
        Change::VerifiedClosed { current: target, receipt }
            if target == current && !receipt.trim().is_empty() => Some(receipt),
        _ => None,
    });
    let closure = closures.next();
    if closure.is_some() && closures.next().is_some() {
        return Delta::Conflict;
    }

    let relevant = |transfer: Transfer<'a>| {
        transfer.source == entry.pointer
            && transfer.destination != transfer.source
            && transfer.destination.valid()
            && transfer.destination.issue == entry.pointer.issue
            && (current == entry.pointer || transfer.destination.revision == current.revision)
            && !transfer.authorization.trim().is_empty()
    };
    let mut next = entry;
    let mut proposed = BTreeSet::new();
    proposed.extend(entry.pending.filter(|transfer| relevant(*transfer)));
    for change in &changes {
        if let Change::Authorized(transfer) = *change {
            if relevant(transfer) {
                proposed.insert(transfer);
            }
        }
    }
    if proposed.len() > 1 {
        return Delta::Conflict;
    }
    next.pending = proposed.into_iter().find(|transfer| {
        current == entry.pointer || transfer.destination == current
    });

    if !blocked {
        next.signals = update_signals(entry.pointer, entry.signals, &changes);
    }
    if closure.is_some() && next.pending.is_some() {
        return Delta::Conflict;
    }
    if next.pending.is_none() && !blocked
        && current.owner == entry.pointer.owner
        && current.assignment == entry.pointer.assignment
        && current != entry.pointer
        && changes.contains(&Change::Refresh { source: entry.pointer, current })
    {
        next.pointer = current;
        next.signals = update_signals(current, next.signals, &changes);
    }
    if let Some(receipt) = closure {
        if closure_ready && !blocked && !next.signals.missing_proof && next.pointer == current {
            return Delta::Closed { unload: entry.pointer, receipt };
        }
        return if next == entry { Delta::Unchanged } else { Delta::Sync(next) };
    }

    if let Some(transfer) = next.pending {
        let mut pickups = changes.iter().filter_map(|change| match *change {
            Change::Pickup { transfer: claim, observed, receipt }
                if claim == transfer && observed == current && transfer.destination == current
                    && !receipt.trim().is_empty() =>
                    Some(receipt),
            _ => None,
        });
        if let Some(receipt) = pickups.next() {
            if pickups.next().is_some() {
                return Delta::Conflict;
            }
            if !blocked && !next.signals.missing_proof
                && !update_signals(current, Signals::default(), &changes).missing_proof
            {
                return Delta::Transfer {
                    unload: entry.pointer,
                    destination: Entry {
                        pointer: current,
                        held: false,
                        active: false,
                        signals: Signals::default(),
                        pending: None,
                    },
                    receipt,
                };
            }
        }
    }

    if next == entry { Delta::Unchanged } else { Delta::Sync(next) }
}

fn update_signals<'a>(pointer: Pointer<'a>, flags: Signals, changes: &BTreeSet<Change<'a>>) -> Signals {
    let pickup = changes.iter().any(|change| matches!(
        *change, Change::PickupReceived { current, receipt }
            if current == pointer && !receipt.trim().is_empty()
    ));
    let proof = changes.iter().any(|change| matches!(
        *change, Change::ProofReceived { current, receipt }
            if current == pointer && !receipt.trim().is_empty()
    ));
    Signals {
        missing_pickup: !pickup && (flags.missing_pickup || changes.contains(&Change::MissingPickup(pointer))),
        missing_proof: !proof && (flags.missing_proof || changes.contains(&Change::MissingProof(pointer))),
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request<'a> {
    schema: u8,
    #[serde(borrow)]
    entry: Entry<'a>,
    #[serde(borrow)]
    current: Pointer<'a>,
    #[serde(borrow)]
    changes: Vec<Event<'a>>,
}

fn token(value: &str) -> bool {
    !value.is_empty() && value.len() <= 160
        && value.bytes().all(|byte| byte.is_ascii_alphanumeric() || b"-_.:".contains(&byte))
}

fn wire_pointer(pointer: Pointer<'_>, issue: &str) -> bool {
    pointer.valid() && pointer.issue == issue
        && pointer.owner.len() <= 120
        && pointer.owner.chars().all(|ch| ch.is_alphanumeric() || " -_.:&(),/·".contains(ch))
        && token(pointer.assignment) && token(pointer.identity)
        && pointer.revision.len() == 64
        && pointer.revision.bytes().all(|byte| byte.is_ascii_digit() || (b'A'..=b'F').contains(&byte))
}

fn wire_transfer(transfer: Transfer<'_>, issue: &str) -> bool {
    wire_pointer(transfer.source, issue) && wire_pointer(transfer.destination, issue)
        && transfer.source != transfer.destination && token(transfer.authorization)
}

fn wire_change(change: Change<'_>, issue: &str) -> bool {
    match change {
        Change::Authorized(transfer) => wire_transfer(transfer, issue),
        Change::Pickup { transfer, observed, receipt } =>
            wire_transfer(transfer, issue) && wire_pointer(observed, issue) && token(receipt),
        Change::Refresh { source, current } =>
            wire_pointer(source, issue) && wire_pointer(current, issue),
        Change::VerifiedClosed { current, receipt } | Change::PickupReceived { current, receipt }
        | Change::ProofReceived { current, receipt } => wire_pointer(current, issue) && token(receipt),
        Change::MissingPickup(current) | Change::MissingProof(current) => wire_pointer(current, issue),
    }
}

/// A single advisory lookup. Request receipt tokens denote evidence already
/// checked by the upstream reader and do not confer authorization.
pub fn run(root: &Path, request: &str) -> crate::Result<serde_json::Value> {
    let payload: Request<'_> = serde_json::from_str(request)
        .map_err(|_| "invalid watch-issues request".to_owned())?;
    let issue = payload.current.issue;
    if payload.schema != 1
        || !wire_pointer(payload.current, issue)
        || !wire_pointer(payload.entry.pointer, issue)
        || payload.entry.pending.is_some_and(|transfer| {
            !wire_transfer(transfer, issue) || transfer.source != payload.entry.pointer
        })
        || payload.changes.iter().any(|event| !token(event.identity) || !wire_change(event.change, issue))
    {
        return Err("invalid watch-issues operational identity".into());
    }

    let (revision, closed, index_matches, archive_matches) = crate::workspace::watch_inputs(root, issue)?;
    let delta = if payload.current.revision != revision || payload.changes.iter().any(|event| {
        matches!(event.change, Change::VerifiedClosed { current, .. }
            if current == payload.current && !closed)
    }) {
        Delta::Conflict
    } else {
        let delta = reconcile_with_closure_readiness(
            payload.entry,
            payload.current,
            &payload.changes,
            index_matches && archive_matches,
        );
        if closed && matches!(delta, Delta::Transfer { .. }) {
            Delta::Unchanged
        } else {
            delta
        }
    };
    Ok(serde_json::json!({
        "schema": 1,
        "revision": revision,
        "closed": closed,
        "sync_index": !index_matches,
        "sync_archive": closed && !archive_matches,
        "delta": delta,
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn reconcile<'a>(entry: Entry<'a>, current: Pointer<'a>, changes: &[Event<'a>]) -> Delta<'a> {
        reconcile_with_closure_readiness(entry, current, changes, true)
    }

    const SOURCE: Pointer<'static> = Pointer {
        issue: "WS-278", owner: "Server", assignment: "old", revision: "r1", identity: "p1",
    };
    const DESTINATION: Pointer<'static> = Pointer {
        owner: "Workflow", assignment: "new", revision: "r2", identity: "p2", ..SOURCE
    };
    const ENTRY: Entry<'static> = Entry {
        pointer: SOURCE,
        held: false,
        active: false,
        signals: Signals { missing_pickup: false, missing_proof: false },
        pending: None,
    };
    const MOVE: Transfer<'static> = Transfer {
        source: SOURCE, destination: DESTINATION, authorization: "main-release",
    };
    const AUTH: Event<'static> = Event { identity: "auth", change: Change::Authorized(MOVE) };
    const PICKUP: Event<'static> = Event {
        identity: "pickup",
        change: Change::Pickup { transfer: MOVE, observed: DESTINATION, receipt: "receipt" },
    };

    #[test]
    fn unchanged_and_repeated_missing_signal() {
        assert_eq!(reconcile(ENTRY, SOURCE, &[]), Delta::Unchanged);
        let missing = Event { identity: "miss", change: Change::MissingProof(SOURCE) };
        let expected = Entry { signals: Signals { missing_proof: true, ..ENTRY.signals }, ..ENTRY };
        assert_eq!(reconcile(ENTRY, SOURCE, &[missing, missing]), Delta::Sync(expected));
        assert_eq!(reconcile(expected, SOURCE, &[missing]), Delta::Unchanged);
        let proof = Event {
            identity: "proof",
            change: Change::ProofReceived { current: SOURCE, receipt: "matching" },
        };
        assert_eq!(reconcile(expected, SOURCE, &[proof, missing]), Delta::Sync(ENTRY));
        let missing_pickup = Event {
            identity: "miss-pickup", change: Change::MissingPickup(SOURCE),
        };
        let pickup = Event {
            identity: "original-pickup",
            change: Change::PickupReceived { current: SOURCE, receipt: "matching-pickup" },
        };
        assert_eq!(reconcile(ENTRY, SOURCE, &[missing_pickup, pickup]), Delta::Unchanged);
    }

    #[test]
    fn transfer_requires_authorization_and_exact_pickup() {
        assert_eq!(reconcile(ENTRY, DESTINATION, &[PICKUP]), Delta::Unchanged);
        let pending = Entry { pending: Some(MOVE), ..ENTRY };
        assert_eq!(reconcile(ENTRY, DESTINATION, &[AUTH]), Delta::Sync(pending));
        let wrong = Event {
            identity: "wrong",
            change: Change::Pickup {
                transfer: MOVE,
                observed: Pointer { identity: "foreign", ..DESTINATION },
                receipt: "wrong",
            },
        };
        assert_eq!(reconcile(pending, DESTINATION, &[wrong]), Delta::Unchanged);
        let destination = Entry { pointer: DESTINATION, ..ENTRY };
        let expected = Delta::Transfer { unload: SOURCE, destination, receipt: "receipt" };
        assert_eq!(reconcile(ENTRY, DESTINATION, &[PICKUP, AUTH]), expected);
        assert_eq!(reconcile(pending, DESTINATION, &[PICKUP, PICKUP]), expected);
        assert_eq!(reconcile(destination, DESTINATION, &[AUTH, PICKUP]), Delta::Unchanged);
    }

    #[test]
    fn stale_or_competing_destinations_do_not_unload() {
        let pending = Entry { pending: Some(MOVE), ..ENTRY };
        assert_eq!(reconcile(ENTRY, SOURCE, &[AUTH, PICKUP]), Delta::Sync(pending));
        let competitor = Event {
            identity: "other",
            change: Change::Authorized(Transfer {
                destination: Pointer { owner: "Other", ..DESTINATION }, ..MOVE
            }),
        };
        assert_eq!(reconcile(ENTRY, DESTINATION, &[AUTH, PICKUP, competitor]), Delta::Conflict);
        assert_eq!(reconcile(ENTRY, DESTINATION, &[AUTH, Event { identity: "auth", ..PICKUP }]),
            Delta::Conflict);
    }

    #[test]
    fn held_entry_retains_ownership_without_raise_or_transfer() {
        let held = Entry { held: true, ..ENTRY };
        let missed = Event { identity: "miss", change: Change::MissingPickup(SOURCE) };
        assert_eq!(reconcile(held, SOURCE, &[missed]), Delta::Unchanged);
        let pending = Entry { pending: Some(MOVE), ..held };
        assert_eq!(reconcile(held, DESTINATION, &[AUTH, PICKUP]), Delta::Sync(pending));
        let active = Entry { active: true, ..ENTRY };
        let active_pending = Entry { pending: Some(MOVE), ..active };
        assert_eq!(reconcile(active, DESTINATION, &[AUTH, PICKUP]), Delta::Sync(active_pending));
    }

    #[test]
    fn refresh_only_syncs_matching_new_revision_and_closure_requires_proof() {
        let newer = Pointer { revision: "r2", identity: "new-pointer", ..SOURCE };
        let refresh = Event {
            identity: "rev", change: Change::Refresh { source: SOURCE, current: newer },
        };
        let close = Event {
            identity: "closure",
            change: Change::VerifiedClosed { current: newer, receipt: "warden-verified" },
        };
        assert_eq!(reconcile(ENTRY, SOURCE, &[refresh, close]), Delta::Unchanged);
        assert_eq!(reconcile(ENTRY, newer, &[refresh]), Delta::Sync(Entry { pointer: newer, ..ENTRY }));
        assert_eq!(reconcile(ENTRY, newer, &[close]), Delta::Unchanged);
        let current_entry = Entry { pointer: newer, ..ENTRY };
        assert_eq!(reconcile(current_entry, newer, &[close]), Delta::Closed {
            unload: newer, receipt: "warden-verified",
        });
    }

    #[test]
    fn unresolved_proof_blocks_both_unload_paths() {
        let signals = Signals { missing_proof: true, ..ENTRY.signals };
        let entry = Entry { signals, ..ENTRY };
        let pending = Entry { pending: Some(MOVE), ..entry };
        let proof = Event {
            identity: "proof",
            change: Change::ProofReceived { current: SOURCE, receipt: "original-proof" },
        };
        let close = Event {
            identity: "close",
            change: Change::VerifiedClosed { current: SOURCE, receipt: "independent" },
        };
        assert_eq!(reconcile(entry, DESTINATION, &[AUTH, PICKUP]), Delta::Sync(pending));
        assert!(matches!(reconcile(pending, DESTINATION, &[PICKUP, proof]), Delta::Transfer { .. }));
        assert_eq!(reconcile(entry, SOURCE, &[close]), Delta::Unchanged);
        assert!(matches!(reconcile(entry, SOURCE, &[close, proof]), Delta::Closed { .. }));
        assert_eq!(reconcile(Entry { held: true, ..ENTRY }, SOURCE, &[close]), Delta::Unchanged);
    }

    #[test]
    fn pending_survives_reads_before_destination_is_current() {
        let pending = Entry { pending: Some(MOVE), ..ENTRY };
        assert_eq!(reconcile(ENTRY, SOURCE, &[AUTH]), Delta::Sync(pending));
        assert_eq!(reconcile(pending, SOURCE, &[]), Delta::Unchanged);
        assert_eq!(reconcile(pending, SOURCE, &[PICKUP]), Delta::Unchanged);
        assert!(matches!(reconcile(pending, DESTINATION, &[PICKUP]), Delta::Transfer { .. }));

        let stale = Pointer { revision: "r3", identity: "p3", ..DESTINATION };
        assert_eq!(reconcile(pending, stale, &[PICKUP]), Delta::Sync(ENTRY));
        let competing = Event {
            identity: "competing",
            change: Change::Authorized(Transfer { destination: stale, ..MOVE }),
        };
        assert_eq!(reconcile(pending, SOURCE, &[competing]), Delta::Conflict);
    }

    #[test]
    fn matching_refresh_and_closure_unload_original_in_one_batch() {
        let latest = Pointer { revision: "r2", identity: "latest", ..SOURCE };
        let refresh = Event {
            identity: "refresh",
            change: Change::Refresh { source: SOURCE, current: latest },
        };
        let closure = Event {
            identity: "closed",
            change: Change::VerifiedClosed { current: latest, receipt: "independent" },
        };
        let events = [closure, refresh];
        assert_eq!(reconcile(ENTRY, latest, &events), Delta::Closed {
            unload: SOURCE,
            receipt: "independent",
        });
        assert_eq!(reconcile(Entry { active: true, ..ENTRY }, latest, &events), Delta::Unchanged);
        assert_eq!(reconcile(Entry { held: true, ..ENTRY }, latest, &events), Delta::Unchanged);
        let signals = Signals { missing_proof: true, ..ENTRY.signals };
        assert_eq!(reconcile(Entry { signals, ..ENTRY }, latest, &events), Delta::Sync(Entry {
            pointer: latest, signals, ..ENTRY
        }));
        let competitor = Event {
            identity: "competing",
            change: Change::Authorized(Transfer { destination: latest, ..MOVE }),
        };
        assert_eq!(reconcile(ENTRY, latest, &[closure, refresh, competitor]), Delta::Conflict);
    }

    #[test]
    fn missing_derived_state_blocks_closure_without_losing_refresh_or_proof() {
        let latest = Pointer { revision: "r2", identity: "latest", ..SOURCE };
        let entry = Entry { signals: Signals { missing_proof: true, ..ENTRY.signals }, ..ENTRY };
        let refresh = Event {
            identity: "refresh", change: Change::Refresh { source: SOURCE, current: latest },
        };
        let receipt = Event {
            identity: "proof",
            change: Change::ProofReceived { current: latest, receipt: "matching" },
        };
        let closure = Event {
            identity: "closed",
            change: Change::VerifiedClosed { current: latest, receipt: "independent" },
        };
        let refreshed = Entry { pointer: latest, ..ENTRY };
        assert_eq!(
            reconcile_with_closure_readiness(entry, latest, &[closure, refresh, receipt], false),
            Delta::Sync(refreshed),
        );
        assert_eq!(
            reconcile_with_closure_readiness(refreshed, latest, &[closure], false),
            Delta::Unchanged,
        );
        assert_eq!(
            reconcile(refreshed, latest, &[closure]),
            Delta::Closed { unload: latest, receipt: "independent" },
        );
        let auth = Event {
            identity: "auth",
            change: Change::Authorized(Transfer { destination: latest, ..MOVE }),
        };
        assert_eq!(
            reconcile_with_closure_readiness(entry, latest, &[closure, refresh, auth], false),
            Delta::Conflict,
        );
    }

    #[test]
    fn wire_contract_rejects_unknown_fields_and_untagged_changes() {
        let json = serde_json::json!({
            "schema": 1, "entry": ENTRY, "current": DESTINATION, "changes": [AUTH, PICKUP],
        });
        let text = json.to_string();
        let request: Request<'_> = serde_json::from_str(&text).unwrap();
        assert_eq!(request.changes, vec![AUTH, PICKUP]);

        let mut wrong = json.clone();
        wrong["entry"]["narrative"] = serde_json::json!("unknown");
        assert!(serde_json::from_str::<Request<'_>>(&wrong.to_string()).is_err());
        let mut wrong = json;
        wrong["changes"][0]["change"]["kind"] = serde_json::json!("unsupported");
        assert!(serde_json::from_str::<Request<'_>>(&wrong.to_string()).is_err());
    }
}
