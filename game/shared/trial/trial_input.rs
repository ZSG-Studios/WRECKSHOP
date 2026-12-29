//! Observation value for GameplayZero and GameplayImpaired.
//! The parent supplies the existing game value, unchanged.
#![cfg(debug_assertions)]

use std::num::NonZeroU64;

use super::InputIntent;
use super::occurrence::AppendKind;

/// One observed formation. Genuine repeats retain the same root.
#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub(crate) struct FormationRef(NonZeroU64);

impl FormationRef {
    pub(crate) const fn new(source: NonZeroU64) -> Self {
        Self(source)
    }

    pub(crate) const fn as_nonzero(self) -> NonZeroU64 {
        self.0
    }

    pub(crate) const fn get(self) -> u64 {
        self.0.get()
    }
}

/// One actual queue invocation, distinct even when the intent repeats.
#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub(crate) struct QueueRef(NonZeroU64);

impl QueueRef {
    pub(crate) const fn new(source: NonZeroU64) -> Self {
        Self(source)
    }

    pub(crate) const fn as_nonzero(self) -> NonZeroU64 {
        self.0
    }

    pub(crate) const fn get(self) -> u64 {
        self.0.get()
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub(crate) struct SourcePair {
    pub(crate) formation: FormationRef,
    pub(crate) occurrence: QueueRef,
}

/// Producer facts only. The event comes from the formation and the kind
/// comes from this invocation, independent of any later observation order.
#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub(crate) struct SourceProvenance {
    pub(crate) event: u8,
    pub(crate) kind: AppendKind,
    pub(crate) pair: SourcePair,
}

#[derive(serde::Serialize, serde::Deserialize)]
pub(crate) struct TrialInputV1 {
    intent: InputIntent,
    provenance: SourceProvenance,
}

impl TrialInputV1 {
    pub(super) fn new(intent: InputIntent, provenance: SourceProvenance) -> Self {
        Self { intent, provenance }
    }

    pub(crate) fn intent(&self) -> &InputIntent {
        &self.intent
    }

    pub(super) fn provenance(&self) -> SourceProvenance {
        self.provenance
    }
}
