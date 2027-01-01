use super::observation_failure_record;
use std::io;

const CAPTURE: &str = r#"{"pid":41,"capture":"owned"}"#;

include!("observation_failure_keeps_job_accounting_when_drain_fails.rs");
include!("observation_failure_does_not_substitute_a_stop_error_for_the_first_error.rs");
include!("observation_failure_leaves_unavailable_job_accounting_absent.rs");
