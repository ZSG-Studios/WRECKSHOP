//! Selected workspace packaging only. The reviewed scope is an input, never
//! synthesized from the build, the primary outputs or an earlier receipt.
use super::*;
use crate::{inventory::Scope, slots::Slot};
use regex::Regex;
use std::collections::BTreeMap;

const ROLE: &str = "workspace/build->workspace/test";
const TARGET: &str = "x86_64-pc-windows-gnullvm";
const FILE: &str = "wreckshop-private-files.exe";
const BUILD: &str = "build/debug/wreckshop-private-files.exe";
const TEST: &str = "build/debug/deps/wreckshop-private-files.exe";
const SOURCE: &str = "build/private-files.json";
const TREE: &str = "build/pipeline/private-files";
const PROJECT: &str = "tools/pipeline/domains/daybreak/native";

fn snapshot(root: &Path, name: &str, files: &mut BTreeMap<String,String>) -> Result<()> {
    let path = root.join(name);
    if plain(&path)?.is_dir() {
        ordinary(&path,false)?;
        for child in fs::read_dir(path)? {
            let leaf = child?.file_name().into_string().map_err(|_| "invalid helper source path")?;
            snapshot(root,&format!("{name}/{leaf}"),files)?;
        }
    } else {
        files.insert(name.to_owned(),hash(&path)?);
    }
    Ok(())
}

// Mirror private_files.lua fingerprint() and files.lua byte ordering.
fn inputs(root: &Path, image: &Value) -> Result<()> {
    let mut files = BTreeMap::new();
    for name in [PROJECT,"game/shared/networking/connection/private_process.rs",
        "game/shared/networking/connection/private_windows.rs","game/shared/networking/connection/private_unix.rs",
        ".cargo","tools/pipeline/domains/build/private_files.lua","tools/pipeline/domains/build/cargo.lua",
        "tools/pipeline/backends/windows/build.lua"] {
        snapshot(root,name,&mut files)?;
    }
    require(files.contains_key(&format!("{PROJECT}/src/main.rs")) &&
        files.get(&format!("{PROJECT}/Cargo.toml")).map(String::as_str) == image["manifestSha256"].as_str() &&
        files.get(&format!("{PROJECT}/Cargo.lock")).map(String::as_str) == image["lockSha256"].as_str(),
        "private helper manifest or lock changed")?;
    let lines = files.iter().map(|(key,sha)| format!("{sha}  {key}")).collect::<Vec<_>>();
    require(image["inputsSha256"] == digest(lines.join("\n").as_bytes()), "private helper inputs changed")
}

pub(crate) fn review<'a>(slot: &Slot, ticket: &Value, scope: &'a Scope) -> Result<(&'a Value,PathBuf)> {
    let grant = scope.private_helper.as_ref().ok_or("missing reviewed privateHelper scope")?;
    let image = &grant["image"];
    require(matches!(field(ticket,"phase")?, "empty"|"cache-only"), "private helper unavailable for this phase")?;
    require(*grant == json!({"schema":1,"role":ROLE,"slot":slot.name,"job":ticket["job"],
        "phase":ticket["phase"],"ownerRootSha256":slot.registration(ticket)?["ownerRootSha256"],"image":image}),
        "wrong private helper owner, role or phase")?;
    require([BUILD,TEST,SOURCE].iter().all(|name| scope.owned(name)) && scope.owned_tree(TREE),
        "unowned or retained private helper output")?;
    require(cfg!(all(windows,target_arch="x86_64")) && image["target"] == TARGET && image["file"] == FILE &&
        image.as_object().is_some_and(|map| map.len() == 8), "invalid private helper platform or image")?;
    let hex = Regex::new("^[A-F0-9]{64}$")?;
    for name in ["sha256","inputsSha256","manifestSha256","lockSha256","compilerSha256","linkerSha256"] {
        require(hex.is_match(field(image,name)?),"invalid private helper digest")?;
    }
    inputs(&slot.root,image)?;
    let pins = load(&slot.root.join("tools/pipeline/backends/windows/rust.json"))?;
    let version = field(&pins,"Version")?;
    require(pins["Target"] == TARGET && Regex::new(r"^[0-9]+\.[0-9]+\.[0-9]+$")?.is_match(version),
        "wrong private helper toolchain pin")?;
    let rust = slot.base.join("tools/rust").join(format!("{version}-{TARGET}"));
    Ok((image,rust))
}

fn tools(rust: &Path, image: &Value) -> Result<()> {
    require(image["compilerSha256"] == hash(&rust.join("bin/rustc.exe"))? &&
        image["linkerSha256"] == hash(&rust.join("lib/rustlib").join(TARGET).join("bin/rust-lld.exe"))?,
        "selected private helper compiler or linker changed")
}

fn present(slot: &Slot, relative: &str, file: bool) -> Result<bool> {
    let mut path = slot.base.clone();
    let mut parts = relative.split('/').peekable();
    while let Some(part) = parts.next() {
        path.push(part);
        if !exists(&path)? { return Ok(false); }
        require(plain(&path)?.is_file() == (file && parts.peek().is_none()), "wrong private helper path type")?;
    }
    Ok(true)
}

fn image_at(slot: &Slot, relative: &str, image: &Value) -> Result<()> {
    let path = slot.base.join(relative);
    require(image["sha256"] == hash(&path)? && fs::metadata(path)?.len() > 0,"wrong selected private helper bytes")
}

fn record(path: &Path) -> Result<(Value,String)> {
    ordinary(path,true)?;
    let bytes = fs::read(path)?;
    Ok((serde_json::from_slice(&bytes)?,digest(&bytes)))
}

// Compare the union of attempts, including starts without a terminal receipt.
// Keep history::stamp ordering for both run-name formats without parsing the
// timestamp in the host's local time zone.
fn stamp(name: &str) -> Result<(String,u64,String)> {
    static STAMP: std::sync::LazyLock<Regex> = std::sync::LazyLock::new(|| Regex::new(
        r"^([0-9]{4})-([0-9]{2})-([0-9]{2})([_T])([0-9]{2})-([0-9]{2})-([0-9]{2})(?:_([0-9]{2,})|\.([0-9]{3})Z-[a-f0-9]{8})?(?:-([a-z0-9]+(?:-[a-z0-9]+)*))?$"
    ).unwrap());
    let parts = STAMP.captures(name).ok_or("invalid selected attempt name")?;
    let year: u16 = parts[1].parse()?;
    let month: usize = parts[2].parse()?;
    let day: u8 = parts[3].parse()?;
    let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
    let days = [0,31,if leap {29} else {28},31,30,31,30,31,31,30,31,30,31];
    require(day > 0 && day <= *days.get(month).ok_or("invalid selected month")? &&
        &parts[5] <= "23" && &parts[6] <= "59" && &parts[7] <= "60" &&
        (&parts[4] == "T") == parts.get(9).is_some(), "invalid selected timestamp")?;
    let sequence = parts.get(8).map(|s| s.as_str()).unwrap_or("1").parse::<u64>()?;
    let ms = parts.get(9).map(|s| s.as_str()).unwrap_or("000");
    let label = parts.get(10).map(|s| s.as_str()).unwrap_or("");
    require(sequence >= 1 && label.len() <= 40,"invalid selected attempt suffix")?;
    Ok((format!("{}_{}.{}", &name[..10], &name[11..19], ms),sequence,label.to_owned()))
}

fn latest(slot: &Slot, command: &str, expected: Option<&str>) -> Result<()> {
    let mut attempts = std::collections::BTreeSet::new();
    for tree in ["logs","testing","validation"] {
        let dir = format!("{tree}/workspace/{command}");
        if !present(slot,&dir,false)? { continue; }
        for entry in fs::read_dir(slot.base.join(&dir))? {
            let item = entry?;
            if !plain(&item.path())?.is_dir() { continue; }
            let name = item.file_name().into_string().map_err(|_|"invalid selected run path")?;
            attempts.insert((stamp(&name)?,name));
        }
    }
    let Some(((time,sequence,label),name)) = attempts.pop_last() else {
        return require(expected.is_none(),"missing selected workspace attempt");
    };
    require(!attempts.iter().any(|((t,n,l),_)| *t == time && (*n == sequence || *l != label)),
        "ambiguous newest selected workspace attempt")?;
    require(expected == Some(name.as_str()),"not the latest selected workspace attempt")
}

fn receipt(slot: &Slot, ticket: &Value, source: &Value, command: &str, run: &str) -> Result<String> {
    latest(slot,command,Some(run))?;
    let subject = format!("workspace/{command}");
    let path = slot.base.join("validation").join(&subject).join(run).join("result.json");
    let (row,sha) = record(&path)?;
    require(row["schema"] == 1 && row["subject"] == subject && row["run"] == run &&
        row["validationSlot"] == slot.name && row["validationJob"] == ticket["job"] &&
        row["offline"] == true && row["result"] == "pass" && row["exitCode"] == 0 &&
        row["platform"] == TARGET && row["arch"] == "x86_64" &&
        row["build"]["target"] == TARGET && row["build"]["role"] == command &&
        row["build"]["privateHelper"] == source["privateHelper"] && row["build"]["privateSource"] == *source,
        "wrong selected private helper workspace receipt")?;
    Ok(sha)
}

pub(crate) struct Completion<'a> {
    pub log: &'a str,
    pub step: &'a str,
    pub spec: &'a Value,
}

pub(crate) fn preflight(slot: &Slot, job: &str, command: &str) -> Result<()> {
    if !matches!(command,"build"|"test") { return Ok(()); }
    let ticket = load(&slot.file(".ticket.json"))?;
    require(ticket["job"] == job, "wrong active job")?;
    slot.registered(&ticket)?;
    let scope = Scope::read(&slot.ledger,&ticket)?;
    require(check(slot,&ticket,&scope,command,None)?.is_none(),"unexpected seal before selected start")
}

// Only a completed build may add these fields to its own finished marker.
// A test reads the same source and receipt bytes and re-derives both seals.
pub(crate) fn check(slot: &Slot, ticket: &Value, scope: &Scope, command: &str,
                    finish: Option<Completion<'_>>) -> Result<Option<Value>> {
    inspect(slot,ticket,scope,command,finish,false)
}

// Read-only immediately before Cargo runs a harness. Recheck the newest
// attempted build and the independent sibling copy under the active lease.
pub(crate) fn staged(slot: &Slot, ticket: &Value, scope: &Scope) -> Result<Value> {
    inspect(slot,ticket,scope,"test",None,true)?.ok_or_else(|| "missing staged build seal".into())
}

fn inspect(slot: &Slot, ticket: &Value, scope: &Scope, command: &str,
           finish: Option<Completion<'_>>, staged: bool) -> Result<Option<Value>> {
    if !matches!(command,"build"|"test") { return Ok(None); }
    let (image,rust) = review(slot,ticket,scope)?;
    tools(&rust,image)?;
    let cargo_target = present(slot,&format!("{TREE}/windows/x86_64"),false)?;
    let sibling = present(slot,TEST,true)?;
    if command == "build" && finish.is_none() && !present(slot,SOURCE,true)? {
        require(!cargo_target && !sibling && !present(slot,BUILD,true)?, "unsealed selected private helper output")?;
        latest(slot,command,None)?;
        return Ok(None);
    }
    require(cargo_target && (sibling || command != "test" || (!staged && finish.is_none())),
        "unexpected selected helper outputs")?;
    if sibling { image_at(slot,TEST,image)?; }
    image_at(slot,BUILD,image)?;
    let (source,source_sha) = record(&slot.base.join(SOURCE))?;
    let run = field(&source,"run")?;
    let log = field(&source,"log")?;
    let step = field(&source,"step")?;
    require(Regex::new(&format!(r"^{}-step-[0-9a-f]{{32}}\.log$",slot.name))?.is_match(log) &&
        source == json!({"schema":1,"role":ROLE,"slot":slot.name,"job":ticket["job"],"phase":ticket["phase"],
            "ownerRootSha256":slot.registration(ticket)?["ownerRootSha256"],"scopeSha":ticket["scopeSha"],
            "run":run,"log":log,"step":step,"privateHelper":image}), "wrong private helper provenance")?;
    let path = slot.ledger.join(log);
    ordinary(&path,true)?;
    let [request,started,finished] = driver::names(&path);
    let (build,request_sha) = record(&request)?;
    require(request_sha == step && build["slot"] == slot.name && build["job"] == ticket["job"] &&
        build["scopeSha"] == ticket["scopeSha"] && build["action"] == "consume" && build["task"] == "ws-slot" && build["offline"] == true &&
        build["data"] == json!(slot.base) && build["log"] == log && slots::selected_command(&build)? == "build" &&
        load(&started)? == json!({"step":step}), "wrong private helper build request")?;
    let receipt_sha = receipt(slot,ticket,&source,"build",run)?;
    let seal = json!({"step":step,"privateSourceSha256":source_sha,"privateReceiptSha256":receipt_sha});
    if command == "build" && let Some(active) = &finish {
        require(active.log == log && active.step == step && field(active.spec,"run")? == run,
            "wrong active private helper build")?;
        return Ok(Some(seal));
    }
    require(exists(&finished)? && load(&finished)? == seal, "missing or changed private helper build seals")?;
    if staged { return Ok(Some(seal)); }
    if let Some(active) = finish {
        let test = field(active.spec,"run")?;
        require(test != run && active.log != log && active.step != step, "reused private helper build identity")?;
        receipt(slot,ticket,&source,"test",test)?;
    }
    Ok(None)
}
