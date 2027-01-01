mod desk;
mod grant;
mod repair;
mod rpc;
mod workspace;

use desk::Side;
use std::path::PathBuf;

type Result<T> = std::result::Result<T, String>;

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
                "wreckshop-main [--root CHECKOUT] codex|claude COMMAND [arguments]\n{}",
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
    let result = rpc::invoke(&root, side, &action, args)?;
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
