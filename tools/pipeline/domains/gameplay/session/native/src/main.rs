//! Offline replay of captured multiplayer evidence. No child roles or sockets.
use serde_json::{json, Value};
use std::{env, fs, io::Write, path::Path};

mod clock;
mod dispatch;
mod replacement;
mod rejoin;

type Outcome = Result<(), &'static str>;

fn read(path: &Path) -> Value {
    serde_json::from_slice(&fs::read(path).expect("read gameplay source")).expect("gameplay JSON")
}

#[derive(serde::Serialize)]
struct Receipt<'a> {
    suite: &'a str,
    id: &'a str,
    observed: &'a str,
    layer: &'static str,
    reader: &'static str,
}

fn main() {
    let args: Vec<_> = env::args_os().skip(1).collect();
    assert_eq!(args.len(), 5, "suite, case, source file, fixture directory, output directory");
    let suite = args[0].to_str().unwrap();
    let id = args[1].to_str().unwrap();
    let spec = read(Path::new(&args[2]));
    let root = Path::new(&args[3]);
    let work = Path::new(&args[4]);
    assert_eq!(spec["id"], id);
    let verdict = match suite {
        "gameplay-replacement" => replacement::replay(&spec, read(&root.join("replacement.json")), work),
        "gameplay-rejoin" => rejoin::replay(&spec, read(&root.join("rejoin-plans.json")), work),
        _ => panic!("unregistered gameplay suite"),
    };
    let observed = verdict.err().unwrap_or("pass");
    let mut file = fs::File::create_new(work.join("observed.json")).expect("new observation");
    let row = Receipt { suite, id, observed, layer: "offline-replay", reader: "rust-replay" };
    serde_json::to_writer(&mut file, &row).unwrap();
    writeln!(file).unwrap();
    assert_eq!(spec["expect"], observed, "{suite}/{id} unexpected evidence outcome");
}
