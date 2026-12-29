//! Proposed fixed local gameplay fixture adapter. No paths, IO, threads or actions.
//! Include only on Windows debug gameplay-trial builds after owner admission review.
use crate::runtime::launch::gameplay::{AnchorSource, Mode, Proposal};
use std::{
    num::NonZeroU64,
    sync::{Arc, OnceLock},
};

pub(crate) const RECORD_SCHEMA: u32 = 1;
pub(crate) const MAX_RECORD_BYTES: usize = 512;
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
    MissingSelection,
    HostRefused,
    BindingMismatch,
    DuplicateResult,
    MissingAcceptance,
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
    #[test]
    fn independent_native_fact_is_required() {
        let (scope, mut native, record) = fixture();
        native.byte_offset += 1;
        assert_eq!(admit(record, scope, native), Err(Refusal::InvalidSelection));
    }
    #[test]
    fn wrong_same_run_host_binding_refuses() {
        let (mut scope, native, record) = fixture();
        scope.identity.host_process = NonZeroU64::new(9).unwrap();
        assert_eq!(admit(record, scope, native), Err(Refusal::InvalidSelection));
    }
    #[test]
    fn both_exact_profiles_preserve_base_segment_final() {
        let (scope, native, record) = fixture();
        assert_eq!(admit(record, scope, native), Ok(record));
        let mut other = record;
        other.scope.project_schema = 3;
        other.proposal.mode = Mode::Impaired;
        assert_eq!(admit(other, other.scope, native), Ok(other));
    }
    #[test]
    fn wrong_lead_passive_role_or_window_refuses() {
        let (scope, native, record) = fixture();
        let mut wrong = record;
        wrong.minimum_lead = 300;
        assert!(admit(wrong, scope, native).is_err());
        wrong = record;
        wrong.scope.passive_b = false;
        assert!(admit(wrong, scope, native).is_err());
        wrong = record;
        wrong.proposal.final_tick += 1;
        assert!(admit(wrong, scope, native).is_err());
    }
    #[test]
    fn missing_refused_and_mismatched_acceptance_never_dispatch() {
        let (scope, _, record) = fixture();
        assert!(accepted(None, scope, record.proposal).is_err());
        let receipt = ReceiptRecord {
            schema: 1,
            scope,
            value: ResultValue::HostRefused,
        };
        assert_eq!(
            accepted(Some(receipt), scope, record.proposal),
            Err(Refusal::HostRefused)
        );
        let mut wrong = record.proposal;
        wrong.anchor_tick += 1;
        assert!(
            accepted(
                Some(ReceiptRecord {
                    value: ResultValue::Accepted(wrong),
                    ..receipt
                }),
                scope,
                record.proposal
            )
            .is_err()
        );
    }
    #[test]
    fn exact_independently_observed_acceptance_matches() {
        let (scope, _, record) = fixture();
        let receipt = ReceiptRecord {
            schema: 1,
            scope,
            value: ResultValue::Accepted(record.proposal),
        };
        assert_eq!(
            accepted(Some(receipt), scope, record.proposal),
            Ok(record.proposal)
        );
    }
    #[cfg(feature = "server")]
    #[test]
    fn absent_then_one_selection_is_nonblocking_and_single_use() {
        let (scope, native, record) = fixture();
        let host = HostCallbacks::new(scope);
        let mut next = host.next_selection();
        assert!(next().unwrap().is_none());
        host.supply(record, native).unwrap();
        assert!(host.supply(record, native).is_err());
        assert_eq!(next().unwrap().unwrap().proposal, record.proposal);
        assert!(next().is_err());
    }
    #[cfg(feature = "server")]
    #[test]
    fn actual_refusal_publishes_once_without_raw_error() {
        let (scope, native, record) = fixture();
        let host = HostCallbacks::new(scope);
        host.supply(record, native).unwrap();
        host.publisher()(Err("synthetic refusal"));
        assert_eq!(host.observed().unwrap().value, ResultValue::HostRefused);
        host.publisher()(Err("second synthetic refusal"));
        assert_eq!(host.observed().unwrap().value, ResultValue::HostRefused);
    }
    #[test]
    fn incompatible_edition_is_not_the_impaired_schema() {
        let (scope, native, record) = fixture();
        let mut bad = record;
        bad.scope.project_schema = 4;
        bad.proposal.mode = Mode::Impaired;
        assert!(admit(bad, bad.scope, native).is_err());
        assert_eq!(scope.project_schema, 3);
    }
    #[cfg(feature = "server")]
    #[test]
    fn only_actual_host_bind_supplies_the_accepted_proposal() {
        use crate::runtime::launch::gameplay::HostStartup;
        let (scope, native, record) = fixture();
        let core = HostCallbacks::new(scope);
        core.supply(record, native).unwrap();
        let selection = core.next_selection()().unwrap().unwrap();
        let mut host = HostStartup::unarmed(Mode::Zero);
        let actual = host
            .bind(
                selection.proposal,
                selection.retained_source,
                selection.minimum_anchor_lead,
                10,
                |_| Ok(()),
            )
            .unwrap();
        core.publisher()(Ok(actual));
        assert_eq!(
            core.observed().unwrap().value,
            ResultValue::Accepted(actual.proposal())
        );
        assert!(
            host.bind(
                selection.proposal,
                selection.retained_source,
                selection.minimum_anchor_lead,
                10,
                |_| Ok(())
            )
            .is_err()
        );
    }
}
