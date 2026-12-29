//! Owned application copies retain source provenance.
#![cfg(debug_assertions)]

use super::carrier::TrialCarrier;
use super::trial_input::TrialInputV1;

impl TrialCarrier {
    /// Copy this invocation for the caller's single owned append.
    /// The borrowed original remains the completion witness. No append occurs here.
    #[must_use]
    pub(crate) fn owned_for_append(&self) -> Self {
        match self {
            Self::Observed(value) => {
                Self::Observed(TrialInputV1::new(*value.intent(), value.provenance()))
            }
            Self::EvidenceUnavailable(intent) => Self::EvidenceUnavailable(*intent),
        }
    }
}
