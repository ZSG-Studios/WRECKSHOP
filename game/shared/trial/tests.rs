//! Independent local cases only. No inferred delivery or fixture activation.
use super::*;

fn right(event: u8) -> InputIntent {
    InputIntent {
        epoch: 1,
        sequence: 2 + u64::from(event),
        target_tick: 1012 + u64::from(event),
        action: Action::Move(1),
    }
}

include!("cases/tests/owned_copy_keeps_pair_and_retry_gets_a_new_occurrence.rs");

include!("cases/tests/failed_formation_preserves_the_unpaired_action.rs");

include!("cases/tests/full_ledger_preserves_retry_without_reusing_the_first_pair.rs");

include!("cases/tests/missing_and_unsuccessful_callbacks_are_distinct.rs");

#[cfg(feature = "client")]
include!("cases/tests/borrowed_callback_cannot_close_an_unobserved_append.rs");

include!("cases/tests/source_labels_survive_reversed_observation_and_owned_copies.rs");

include!("cases/tests/mismatched_formation_never_labels_another_action.rs");

include!("cases/tests/retry_without_an_original_invocation_is_never_promoted.rs");

#[cfg(feature = "client")]
include!("cases/tests/five_unsettled_offers_fit_and_excess_preserves_the_action.rs");
