//! Local formation and application append observations.
#![cfg(debug_assertions)]

use super::InputIntent;
use super::occurrence::{AppendKind, AppendResult, ObservationError, OccurrenceTracker};
use super::trial_input::{FormationRef, SourcePair, SourceProvenance, TrialInputV1};

#[derive(Clone, Copy)]
pub(crate) struct FormedTrialIntent {
    intent: InputIntent,
    root: Option<FormationRef>,
}

impl FormedTrialIntent {
    /// Retain this value for genuine repeats, including when formation was unobserved.
    pub(crate) fn from_result(
        intent: InputIntent,
        root: Result<FormationRef, ObservationError>,
    ) -> Self {
        Self {
            intent,
            root: root.ok(),
        }
    }

    pub(crate) fn intent(&self) -> &InputIntent {
        &self.intent
    }
}

/// A missing pair is explicit evidence loss within the same trial schema.
#[derive(serde::Serialize, serde::Deserialize)]
pub(crate) enum TrialCarrier {
    Observed(TrialInputV1),
    EvidenceUnavailable(InputIntent),
}

/// Local after-call handle only. Retain before moving a carrier into an append.
pub(crate) struct AppendWitness {
    intent: InputIntent,
    pair: Option<SourcePair>,
}

impl TrialCarrier {
    pub(crate) fn witness(&self) -> AppendWitness {
        AppendWitness {
            intent: *self.intent(),
            pair: self.pair(),
        }
    }

    pub(crate) fn intent(&self) -> &InputIntent {
        match self {
            Self::Observed(value) => value.intent(),
            Self::EvidenceUnavailable(intent) => intent,
        }
    }

    pub(crate) fn provenance(&self) -> Option<SourceProvenance> {
        match self {
            Self::Observed(value) => Some(value.provenance()),
            Self::EvidenceUnavailable(_) => None,
        }
    }

    pub(crate) fn pair(&self) -> Option<SourcePair> {
        self.provenance().map(|source| source.pair)
    }
}

#[derive(Default, Clone, Copy)]
pub(crate) struct Losses {
    pub(crate) formation_failures: u64,
    pub(crate) unavailable_pairs: u64,
    pub(crate) unmatched_completions: u64,
}

pub(crate) struct TrialSource<const N: usize> {
    ledger: OccurrenceTracker<N>,
    losses: Losses,
}

impl<const N: usize> TrialSource<N> {
    pub(crate) fn new() -> Self {
        Self {
            ledger: OccurrenceTracker::new(),
            losses: Losses::default(),
        }
    }

    /// Preserve the error at the original observation.
    pub(crate) fn form_result(
        &mut self,
        event: u8,
        intent: InputIntent,
        confirmed_tick: u64,
    ) -> Result<FormationRef, ObservationError> {
        let result = self.ledger.form(event, intent, confirmed_tick);
        if result.is_err() {
            self.losses.formation_failures = self.losses.formation_failures.saturating_add(1);
        }
        result
    }

    /// Alternative projection of the same call. Use exactly one factory per offer.
    pub(crate) fn form(
        &mut self,
        event: u8,
        intent: InputIntent,
        confirmed_tick: u64,
    ) -> Option<FormationRef> {
        self.form_result(event, intent, confirmed_tick).ok()
    }

    pub(crate) fn begin_formed(
        &mut self,
        formed: &FormedTrialIntent,
        kind: AppendKind,
    ) -> TrialCarrier {
        self.begin(formed.intent, formed.root, kind)
    }

    /// Caller supplies the original root. Never look up a root by matching payloads.
    pub(crate) fn begin(
        &mut self,
        intent: InputIntent,
        root: Option<FormationRef>,
        kind: AppendKind,
    ) -> TrialCarrier {
        if let Some(root) = root {
            let matches = self
                .ledger
                .formations()
                .any(|f| f.root == root && f.intent == intent);
            if matches {
                if let Ok(value) = self.ledger.begin_append(root, kind) {
                    return TrialCarrier::Observed(value);
                }
            }
        }
        self.losses.unavailable_pairs = self.losses.unavailable_pairs.saturating_add(1);
        TrialCarrier::EvidenceUnavailable(intent)
    }

    /// Only a witnessed local result closes a paired invocation. Never infer delivery.
    pub(crate) fn finish(
        &mut self,
        carrier: &TrialCarrier,
        kind: AppendKind,
        result: AppendResult,
    ) {
        self.finish_witness(carrier.witness(), kind, result);
    }

    pub(crate) fn finish_witness(
        &mut self,
        witness: AppendWitness,
        kind: AppendKind,
        result: AppendResult,
    ) {
        let Some(pair) = witness.pair else {
            // Already counted at begin. Do not fabricate a completion reference.
            return;
        };
        if self
            .ledger
            .finish_append(
                pair.formation,
                pair.occurrence,
                witness.intent,
                kind,
                result,
            )
            .is_err()
        {
            self.losses.unmatched_completions = self.losses.unmatched_completions.saturating_add(1);
        }
    }

    pub(crate) fn losses(&self) -> Losses {
        self.losses
    }

    pub(crate) fn ledger(&self) -> &OccurrenceTracker<N> {
        &self.ledger
    }

    /// A local accounting predicate only. Inspect each actual append outcome separately.
    pub(crate) fn locally_accounted(&self) -> bool {
        self.losses.formation_failures == 0
            && self.losses.unavailable_pairs == 0
            && self.losses.unmatched_completions == 0
            && self.ledger.all_calls_accounted_for()
    }
}
