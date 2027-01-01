mod archive;
mod desk;
mod grant;
mod repair;
mod rpc;
mod watchdog;
mod workspace;

use desk::Side;
use std::{
    io::{self, Read},
    path::PathBuf,
};

type Result<T> = std::result::Result<T, String>;

const WATCH_REQUEST_MAX_BYTES: usize = 64 * 1024;

fn run() -> Result<()> {
    let mut args = std::env::args().skip(1);
    let mut root = std::env::current_dir().map_err(|e| e.to_string())?;
    let mut role = args.next();
    if role.as_deref() == Some("--root") {
        root = PathBuf::from(args.next().ok_or("Expected checkout path after --root")?);
        role = args.next();
    }
    let side = match role.as_deref() {
        Some("codex") => Side::Codex,
        Some("claude") => Side::Claude,
        None | Some("help" | "--help" | "-h") => {
            println!(
                "wreckshop-main [--root CHECKOUT] codex|claude COMMAND [arguments]\ncheck-issues: validate the public issue index and folders\ngenerate-issue-index: print the derived public index\narchive-issues: archive eligible closed issue text (Codex)\ncheck-issue-archives: verify archived issue text (Codex)\ncodex issue-start ID PHASE: read a public issue phase baseline\ncodex issue-finish ID PHASE BASELINE: verify a substantive appended record\ncodex watch-issues: read one UTF-8 JSON request from stdin (up to 64 KiB, then EOF)\n{}",
                rpc::help()
            );
            return Ok(());
        }
        _ => return Err("Expected codex or claude as the local MAIN identity".into()),
    };
    let action = args.next().unwrap_or_else(|| "status".into());
    let args: Vec<_> = args.collect();
    if action == "mcp" && args.is_empty() {
        return rpc::serve(&root, side);
    }
    let result = match (action.as_str(), args.as_slice()) {
        ("check-issues", []) => workspace::check_issue_pages(&root)?,
        ("generate-issue-index", []) => {
            print!("{}", workspace::generate_issue_index(&root)?);
            return Ok(());
        }
        ("archive-issues" | "check-issue-archives", []) => {
            side.codex()?;
            archive::run(&root, action == "archive-issues")?
        }
        ("check-issues" | "generate-issue-index" | "archive-issues" | "check-issue-archives", _) => {
            return Err(format!("{action} takes no arguments"));
        }
        ("issue-start", [id, phase]) => {
            side.codex()?;
            workspace::issue_phase(&root, id, phase, None)?
        }
        ("issue-finish", [id, phase, baseline]) => {
            side.codex()?;
            workspace::issue_phase(&root, id, phase, Some(baseline))?
        }
        ("issue-start" | "issue-finish", _) => {
            return Err(format!("Usage: codex {action} ID PHASE{}", if action == "issue-finish" { " BASELINE" } else { "" }));
        }
        ("watch-issues", []) => {
            side.codex()?;
            let mut request = String::new();
            io::stdin()
                .lock()
                .take((WATCH_REQUEST_MAX_BYTES + 1) as u64)
                .read_to_string(&mut request)
                .map_err(|error| format!("Could not read UTF-8 watch-issues request: {error}"))?;
            if request.len() > WATCH_REQUEST_MAX_BYTES {
                return Err("watch-issues request exceeds 64 KiB".into());
            }
            watchdog::run(&root, &request)?
        }
        ("watch-issues", _) => {
            return Err("Usage: codex watch-issues (one UTF-8 JSON request on stdin)".into());
        }
        _ => rpc::invoke(&root, side, &action, args)?,
    };
    println!(
        "{}",
        serde_json::to_string(&result).map_err(|e| e.to_string())?
    );
    Ok(())
}

fn main() {
    if let Err(message) = run() {
        eprintln!("{message}");
        std::process::exit(1);
    }
}
