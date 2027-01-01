use std::ffi::OsStr;
use std::io::{self, Read};

const CANONICAL: &str = "WRECKSHOP_PROTOCOL_DEADLINE_SELECTION";
const MIXED: &str = "Wreckshop_Protocol_Deadline_Selection";
const SENTINEL: &str = "WRECKSHOP_TEST_L198_SENTINEL";
const WORKER_LOG: &str = "WRECKSHOP_WORKER_LOG";

fn main() {
    let mut args = std::env::args_os().skip(1);
    if args.next().as_deref() != Some(OsStr::new("--live")) || args.next().is_some() {
        std::process::exit(43);
    }

    // Worker::load writes Hello only after Worker::spawn returns.
    if io::stdin().lock().read_exact(&mut [0]).is_err() {
        std::process::exit(44);
    }

    if std::env::var_os(CANONICAL).is_some() {
        std::process::exit(45);
    }
    if cfg!(windows) && std::env::var_os(MIXED).is_some() {
        std::process::exit(46);
    }

    let expected_mixed = if cfg!(windows) {
        None
    } else if std::env::var_os("WRECKSHOP_TEST_L198_HOST").as_deref()
        == Some(OsStr::new("worker_launch_selection_respects_platform_key_casing"))
    {
        Some(OsStr::new("ws310-synthetic-selection"))
    } else {
        None
    };
    if std::env::var_os(MIXED).as_deref() != expected_mixed {
        std::process::exit(47);
    }
    if std::env::var_os(SENTINEL).as_deref() != Some(OsStr::new("ws310-synthetic-sentinel")) {
        std::process::exit(48);
    }
    if std::env::var_os(WORKER_LOG).is_some() {
        std::process::exit(49);
    }
    std::process::exit(41);
}
