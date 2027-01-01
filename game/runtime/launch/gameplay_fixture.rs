//! Proposed fixed local gameplay fixture adapter. No paths, IO, threads or actions.
//! Include only on Windows debug gameplay-trial builds after owner admission review.
use crate::runtime::launch::gameplay::{AnchorSource, Mode, Proposal};
use std::{
    num::NonZeroU64,
    sync::{Arc, OnceLock},
};

pub(crate) const RECORD_SCHEMA: u32 = 1;
pub(crate) const MINIMUM_LEAD: u64 = 2700;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct HostIdentity {
    pub run: NonZeroU64,
    pub session: NonZeroU64,
    pub host_process: NonZeroU64,
    pub worker_process: NonZeroU64,
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Scope {
    pub identity: HostIdentity,
    pub project_schema: u32,
    pub stage_sha256: [u8; 32],
    pub host_sha256: [u8; 32],
    pub client_sha256: [u8; 32],
    pub incompatible_sha256: [u8; 32],
    pub worker_sha256: [u8; 32],
    pub script_a_sha256: [u8; 32],
    pub passive_b: bool,
}
impl Scope {
    fn matches_mode(self, _mode: Mode) -> bool {
        self.project_schema == 3
            && self.passive_b
            && [
                self.stage_sha256,
                self.host_sha256,
                self.client_sha256,
                self.incompatible_sha256,
                self.worker_sha256,
                self.script_a_sha256,
            ]
            .iter()
            .all(|digest| *digest != [0; 32])
    }
    fn contains(self, source: AnchorSource) -> bool {
        self.identity
            == HostIdentity {
                run: source.run,
                session: source.session,
                host_process: source.host_process,
                worker_process: source.worker_process,
            }
    }
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct NativeFact {
    pub source: AnchorSource,
    pub byte_offset: u64,
    pub byte_length: NonZeroU64,
    pub row_sha256: [u8; 32],
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct SelectionRecord {
    pub schema: u32,
    pub scope: Scope,
    pub proposal: Proposal,
    pub retained: NativeFact,
    pub minimum_lead: u64,
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Refusal {
    InvalidSelection,
    DuplicateSelection,
    #[cfg(any(feature = "client", test))]
    HostRefused,
    #[cfg(any(feature = "client", test))]
    MissingAcceptance,
    #[cfg(any(feature = "client", test))]
    InvalidAcceptance,
}

/// Inputs to this function are independently supplied by the managed lifecycle
/// owner, never populated by reading a selection record's self-asserted fields.
pub(super) fn admit(
    record: SelectionRecord,
    expected: Scope,
    retained: NativeFact,
) -> Result<SelectionRecord, Refusal> {
    let p = record.proposal;
    if record.schema != RECORD_SCHEMA
        || record.scope != expected
        || !expected.matches_mode(p.mode)
        || !expected.contains(p.source)
        || record.retained != retained
        || p.source != retained.source
        || retained
            .byte_offset
            .checked_add(retained.byte_length.get())
            .is_none()
        || retained.row_sha256 == [0; 32]
        || retained.byte_length.get() > 8192
        || record.minimum_lead != MINIMUM_LEAD
        || p.anchor_tick <= retained.source.tick.get()
        || p.anchor_tick.checked_add(812) != Some(p.segment_tick)
        || p.segment_tick.checked_add(57) != Some(p.final_tick)
    {
        return Err(Refusal::InvalidSelection);
    }
    // Actual current tick / original lead checks remain in same-World HostStartup.
    Ok(record)
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum ResultValue {
    Accepted(Proposal),
    HostRefused,
    BindingMismatch,
}
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct ReceiptRecord {
    pub schema: u32,
    pub scope: Scope,
    pub value: ResultValue,
}

#[cfg(feature = "server")]
#[derive(Clone)]
pub(crate) struct HostCallbacks {
    expected: Scope,
    selection: Arc<OnceLock<SelectionRecord>>,
    result: Arc<OnceLock<ReceiptRecord>>,
}
#[cfg(feature = "server")]
impl HostCallbacks {
    pub(crate) fn new(expected: Scope) -> Self {
        Self {
            expected,
            selection: Arc::new(OnceLock::new()),
            result: Arc::new(OnceLock::new()),
        }
    }
    /// Existing managed owner calls off-tick only, after exact RP41 + SV48 checks.
    pub(crate) fn supply(
        &self,
        record: SelectionRecord,
        native: NativeFact,
    ) -> Result<(), Refusal> {
        let record = admit(record, self.expected, native)?;
        self.selection
            .set(record)
            .map_err(|_| Refusal::DuplicateSelection)
    }
    /// No wait/read/parse on the authoritative update. Missing stays unarmed.
    pub(crate) fn next_selection(
        &self,
    ) -> impl FnMut() -> Result<
        Option<crate::runtime::launch::gameplay::ReviewedSelection>,
        &'static str,
    > + Send
    + Sync
    + 'static {
        let this = self.clone();
        let mut consumed = false;
        move || {
            if consumed {
                return Err("selection already consumed");
            }
            let Some(record) = this.selection.get().copied() else {
                return Ok(None);
            };
            consumed = true;
            Ok(Some(crate::runtime::launch::gameplay::ReviewedSelection {
                proposal: record.proposal,
                retained_source: record.retained.source,
                minimum_anchor_lead: record.minimum_lead,
            }))
        }
    }
    /// Pass directly to ST27; only its actual Host Bound/refusal enters here.
    /// Publishes bounded typed data, never performs tick-side filesystem work.
    pub(crate) fn publisher(
        &self,
    ) -> impl FnOnce(Result<crate::runtime::launch::gameplay::Bound, &'static str>) + Send + Sync + 'static
    {
        let this = self.clone();
        move |observed| {
            let value = match (this.selection.get(), observed) {
                (Some(record), Ok(bound)) if bound.proposal() == record.proposal => {
                    ResultValue::Accepted(bound.proposal())
                }
                (Some(_), Err(_)) => ResultValue::HostRefused,
                _ => ResultValue::BindingMismatch,
            };
            // Fixed single observation; never overwrite an earlier result.
            let _ = this.result.set(ReceiptRecord {
                schema: RECORD_SCHEMA,
                scope: this.expected,
                value,
            });
        }
    }
    /// Existing owner may persist only this actual observation, off-tick.
    pub(crate) fn observed(&self) -> Option<ReceiptRecord> {
        self.result.get().copied()
    }
}

/// Not an external-record validator. The managed owner must first independently
/// verify actual same-Host origin, bounds, stage/images and the planned A/B roles.
/// This final typed comparison never promotes the planned Proposal to a receipt.
#[cfg(any(feature = "client", test))]
pub(crate) fn accepted(
    record: Option<ReceiptRecord>,
    expected: Scope,
    planned: Proposal,
) -> Result<Proposal, Refusal> {
    let record = record.ok_or(Refusal::MissingAcceptance)?;
    if record.schema != RECORD_SCHEMA
        || record.scope != expected
        || !expected.matches_mode(planned.mode)
        || !expected.contains(planned.source)
    {
        return Err(Refusal::InvalidAcceptance);
    }
    match record.value {
        ResultValue::Accepted(actual) if actual == planned => Ok(actual),
        ResultValue::HostRefused => Err(Refusal::HostRefused),
        _ => Err(Refusal::InvalidAcceptance),
    }
}
#[cfg(feature = "client")]
pub(crate) fn read_acceptance(
    record: Option<ReceiptRecord>,
    expected: Scope,
    planned: Proposal,
) -> impl FnOnce() -> Result<Option<Proposal>, String> + Send + Sync + 'static {
    move || {
        accepted(record, expected, planned)
            .map(Some)
            .map_err(|_| "selected Host acceptance unavailable or different".to_owned())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn fixture() -> (Scope, NativeFact, SelectionRecord) {
        let nz = |v| NonZeroU64::new(v).unwrap();
        let source = AnchorSource {
            run: nz(1),
            session: nz(2),
            host_process: nz(3),
            worker_process: nz(4),
            tick: nz(10),
            source_sequence: nz(5),
        };
        let scope = Scope {
            identity: HostIdentity {
                run: source.run,
                session: source.session,
                host_process: source.host_process,
                worker_process: source.worker_process,
            },
            project_schema: 3,
            stage_sha256: [1; 32],
            host_sha256: [2; 32],
            client_sha256: [3; 32],
            incompatible_sha256: [4; 32],
            worker_sha256: [5; 32],
            script_a_sha256: [6; 32],
            passive_b: true,
        };
        let native = NativeFact {
            source,
            byte_offset: 40,
            byte_length: nz(80),
            row_sha256: [7; 32],
        };
        let p = Proposal {
            mode: Mode::Zero,
            source,
            anchor_tick: 3000,
            segment_tick: 3812,
            final_tick: 3869,
        };
        (
            scope,
            native,
            SelectionRecord {
                schema: 1,
                scope,
                proposal: p,
                retained: native,
                minimum_lead: 2700,
            },
        )
    }

    fn exact_profiles() -> [(SelectionRecord, Scope, NativeFact); 2] {
        let (scope, native, record) = fixture();
        let mut other = record;
        other.scope.project_schema = 3;
        other.proposal.mode = Mode::Impaired;
        [(record, scope, native), (other, other.scope, native)]
    }

    fn invalid_selections() -> (Scope, NativeFact, [SelectionRecord; 3]) {
        let (scope, native, record) = fixture();
        let mut lead = record;
        lead.minimum_lead = 300;
        let mut active_b = record;
        active_b.scope.passive_b = false;
        let mut window = record;
        window.proposal.final_tick += 1;
        (scope, native, [lead, active_b, window])
    }

    fn refused_and_mismatched_receipts() -> (Scope, Proposal, ReceiptRecord, ReceiptRecord) {
        let (scope, _, record) = fixture();
        let refused = ReceiptRecord {
            schema: 1,
            scope,
            value: ResultValue::HostRefused,
        };
        let mut wrong = record.proposal;
        wrong.anchor_tick += 1;
        let mismatched = ReceiptRecord {
            value: ResultValue::Accepted(wrong),
            ..refused
        };
        (scope, record.proposal, refused, mismatched)
    }

    fn assert_missing_refused_and_mismatched_acceptance_never_dispatch() {
        let (scope, proposal, refused, mismatched) = refused_and_mismatched_receipts();
        assert!(accepted(None, scope, proposal).is_err());
        assert_eq!(
            accepted(Some(refused), scope, proposal),
            Err(Refusal::HostRefused)
        );
        assert!(accepted(Some(mismatched), scope, proposal).is_err());
    }

    fn assert_wrong_lead_passive_role_or_window_refuses() {
        let (scope, native, [lead, active_b, window]) = invalid_selections();
        for wrong in [lead, active_b, window] {
            assert_eq!(admit(wrong, scope, native), Err(Refusal::InvalidSelection));
        }
        // Exercise the passive-role rule even when the two scopes agree.
        let expected = Scope { passive_b: false, ..scope };
        assert_eq!(active_b.scope, expected);
        assert_eq!(admit(active_b, expected, native), Err(Refusal::InvalidSelection));
    }

    fn matching_receipt() -> (Scope, Proposal, ReceiptRecord) {
        let (scope, _, record) = fixture();
        let receipt = ReceiptRecord {
            schema: 1,
            scope,
            value: ResultValue::Accepted(record.proposal),
        };
        (scope, record.proposal, receipt)
    }

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_fixture/client-independent-native-fact-is-required.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-independent-native-fact-is-required.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_fixture/incompatible-client-independent-native-fact-is-required.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_fixture/client-wrong-same-run-host-binding-refuses.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-wrong-same-run-host-binding-refuses.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_fixture/incompatible-client-wrong-same-run-host-binding-refuses.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_fixture/client-both-exact-profiles-preserve-base-segment-final.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-both-exact-profiles-preserve-base-segment-final.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_fixture/incompatible-client-both-exact-profiles-preserve-base-segment-final.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_fixture/client-wrong-lead-passive-role-or-window-refuses.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-wrong-lead-passive-role-or-window-refuses.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_fixture/incompatible-client-wrong-lead-passive-role-or-window-refuses.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_fixture/client-missing-refused-and-mismatched-acceptance-never-dispatch.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-missing-refused-and-mismatched-acceptance-never-dispatch.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_fixture/incompatible-client-missing-refused-and-mismatched-acceptance-never-dispatch.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_fixture/client-exact-independently-observed-acceptance-matches.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-exact-independently-observed-acceptance-matches.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_fixture/incompatible-client-exact-independently-observed-acceptance-matches.rs");

    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-absent-then-one-selection-is-nonblocking-and-single-use.rs");

    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-actual-refusal-publishes-once-without-raw-error.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_fixture/client-incompatible-edition-is-not-the-impaired-schema.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-incompatible-edition-is-not-the-impaired-schema.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_fixture/incompatible-client-incompatible-edition-is-not-the-impaired-schema.rs");

    #[cfg(feature = "server")]
    include!("cases/gameplay_fixture/server-only-actual-host-bind-supplies-the-accepted-proposal.rs");
}
