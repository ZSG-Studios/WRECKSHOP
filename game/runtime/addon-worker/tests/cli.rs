//! The worker program itself: failures must reach the exit code and standard error.

use std::process::{Command, Stdio};

const WORKER: &str = env!("CARGO_BIN_EXE_wreckshop-worker");

/// Loads and keeps the contract, but declines every request.
const DECLINING: &str = r#"(module
    (memory (export "memory") 1 1)
    (func (export "wreck_buffer") (result i32) (i32.const 1024))
    (func (export "wreck_exchange") (param i32) (result i32) (i32.const 0)))"#;

include!("cases/cli/a_failed_check_ends_the_worker_with_an_error.rs");

include!("cases/cli/a_live_worker_names_the_cause_of_a_failure.rs");

include!("cases/cli/a_measured_worker_runs_inside_the_job.rs");
