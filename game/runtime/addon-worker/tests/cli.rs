//! The worker program itself: a failed check must reach the exit code.

use std::process::{Command, Stdio};

const WORKER: &str = env!("CARGO_BIN_EXE_wreckshop-worker");

/// Loads and keeps the contract, but declines every request.
const DECLINING: &str = r#"(module
    (memory (export "memory") 1 1)
    (func (export "wreck_buffer") (result i32) (i32.const 1024))
    (func (export "wreck_exchange") (param i32) (result i32) (i32.const 0)))"#;

include!("cases/cli/a_failed_check_ends_the_worker_with_an_error.rs");
