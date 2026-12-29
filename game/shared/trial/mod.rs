//! Development-only gameplay input observations.
//! The parent must opt in explicitly for a developer fixture. No default inclusion.
#![cfg(all(debug_assertions, feature = "gameplay-trial"))]

#[cfg(feature = "client")]
use super::networking::InputOutcome;
use super::networking::{Action, InputIntent};

mod application;
mod carrier;
pub(crate) mod gameplay_fixture;
mod gameplay_input;
pub(crate) mod local_fixture;
mod occurrence;
mod owned_append;
#[cfg(feature = "client")]
mod submission;
pub(crate) mod timeline;
mod trial_input;
pub(crate) mod trial_ledger;

pub(crate) use application::TrialApplication;
#[cfg(any(feature = "client", test))]
pub(crate) use application::register_trial;
#[cfg(feature = "server")]
pub(crate) use application::register_trial_host;
pub(crate) use carrier::{FormedTrialIntent, TrialCarrier, TrialSource};
pub(crate) use gameplay_input::GameplayInput;
#[cfg(feature = "client")]
pub(crate) use gameplay_input::bind_gameplay_input;
pub(crate) use occurrence::{AppendKind, AppendResult, ObservationError};
#[cfg(feature = "client")]
pub(crate) use submission::{Recent, TrialRequest, append_setup, append_trial_original};
pub(crate) use trial_input::{FormationRef, QueueRef, SourcePair, SourceProvenance};

#[cfg(test)]
mod tests;

pub(crate) const TRIAL_SCHEMA: u32 = if cfg!(feature = "test-incompatible-client") {
    4
} else {
    3
};

// Only a new movement replays earlier unsettled offers. No update-only retries.
pub(crate) const TRIAL_CAPACITY: usize = 1 + 2 + 3 + 4 + 5;
pub(crate) type TrialLedger = TrialSource<TRIAL_CAPACITY>;
pub(crate) const TRIAL_SOURCE_BYTES: usize = std::mem::size_of::<TrialLedger>();
const _: () = assert!(TRIAL_SOURCE_BYTES <= 1024);
