mod storage;
mod fixture_target;
mod inventory;
mod slots;
mod driver;
#[cfg(unix)]
mod unix_driver;
mod private_image;
mod scenarios;
mod website;
mod notices;

use serde_json::{Value, json};
use std::{env, fs, io, path::{Path, PathBuf}, time::{Duration, Instant}};
use storage::*;

type Result<T> = std::result::Result<T, Box<dyn std::error::Error + Send + Sync>>;

fn require(ok: bool, message: &str) -> Result<()> {
    if ok { Ok(()) } else { Err(message.to_owned().into()) }
}

fn field<'a>(value: &'a Value, name: &str) -> Result<&'a str> {
    value[name].as_str().filter(|s| !s.is_empty()).ok_or_else(|| format!("missing {name}").into())
}

fn main() {
    match dispatch() {
        Ok(result) => println!("{result}"),
        Err(error) => {
            eprintln!("{error}");
            std::process::exit(1);
        }
    }
}

fn dispatch() -> Result<Value> {
    let [_, action, owner, request]: [String; 4] = env::args().collect::<Vec<_>>()
        .try_into().map_err(|_| "expected action, checkout, JSON request")?;
    let spec: Value = serde_json::from_str(&request)?;
    let root = PathBuf::from(owner);
    ordinary(&root, false)?;
    require(root.is_absolute() && dunce::canonicalize(&root)? == root, "expected an ordinary checkout root")?;
    match action.as_str() {
        "slot-case" => scenarios::run(&root, &spec),
        "fixture-target" => fixture_target::compare(&root, &spec),
        "slot" => slots::command(&root, &spec),
        "slot-driver" => driver::step(&root, &spec),
        "site" => website::run(&root, &spec),
        "notices" => notices::run(&root, &spec),
        _ => Err("unknown build helper command".into())
    }
}
