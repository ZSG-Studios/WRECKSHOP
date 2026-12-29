use super::simulator::{schedule, ConfigV1, Error, BASELINE, SEEDED};

include!("cases/identity_and_empty.rs");
include!("cases/fixed_seed_and_tie_order.rs");
include!("cases/total_loss_leaves_decisions_and_no_deliveries.rs");
include!("cases/invalid_configuration_and_duplicate_ids.rs");
