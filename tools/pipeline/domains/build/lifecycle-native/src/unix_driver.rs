//! Unix bootstrap for the shared native slot lifecycle. Only the externally
//! approved scope supplies tool identities. Recovery needs no bootstrap pin.
use super::*;
use crate::{inventory::Scope, slots::Slot};
use std::{env::consts::{ARCH,OS}, os::unix::fs::PermissionsExt, process::Command};

pub(crate) const DIRECTORY: &str = "native-xmake";
const GIT: &str = "/usr/bin/git";
const PATH: &str = "/usr/bin:/bin";

pub(crate) struct Tools {
    pub scope_sha: String,
    linker: PathBuf,
    sdk: Option<PathBuf>,
}

fn target() -> Result<&'static str> {
    match (OS,ARCH) {
        ("linux","x86_64") => Ok("x86_64-unknown-linux-gnu"),
        ("macos","aarch64") => Ok("aarch64-apple-darwin"),
        _ => Err("unsupported Unix validation host".into())
    }
}

fn route(request: &Value) -> Result<()> {
    require(request["xmake_directory"] == DIRECTORY, "unexpected Unix validation driver")?;
    let action = field(request,"action")?;
    if matches!(action,"recover"|"complete") { return require(request["git"] == GIT,"wrong recovery Git"); }
    target()?;
    if action == "init" {
        return require(request["ticket"].is_object() && ["argv","job","task"].iter().all(|k| request.get(*k).is_none()),
            "mixed Unix validation init request");
    }
    require(action == "consume" && request.get("ticket").is_none() && request["task"] == "ws-slot" &&
        request["offline"] == true, "Unix slots require offline ws-slot")?;
    let command = slots::selected_command(request)?;
    require(matches!(command,"setup"|"doctor") &&
        (request["argv"] == json!([command]) || request["argv"] == json!(["--offline",command])),
        "Unix slots permit only offline setup and doctor")
}

pub(crate) fn parent(request: &Value) -> Result<()> {
    route(request)?;
    if matches!(field(request,"action")?,"init"|"consume") {
        require(request.get("log").is_none() && request.get("data").is_none(),"unexpected Unix step context")?;
        for key in env::vars_os().map(|(name,_)| name) {
            let name = key.to_string_lossy();
            require(!name.starts_with("WRECKSHOP_VALIDATION_") && !name.starts_with("WRECKSHOP_FIXTURE_"),
                "nested selected environment")?;
        }
    }
    Ok(())
}

fn external(root: &Path, text: &str, file: bool) -> Result<PathBuf> {
    let path = Path::new(text);
    require(path.is_absolute() && !text.contains(['\0','\n','\r']) &&
        !text.split('/').skip(1).any(|part| matches!(part,""|"."|"..")), "invalid absolute Unix tool path")?;
    let data = root.join(".data");
    let inside = if OS == "macos" {
        Path::new(&text.to_lowercase()).starts_with(data.to_str().ok_or("invalid checkout data path")?.to_lowercase())
    } else { path.starts_with(data) };
    require(!inside,"Unix tool inside checkout data")?;
    ordinary(path,file)?;
    require(fs::canonicalize(path)?.as_os_str() == path.as_os_str(), "noncanonical Unix tool")?;
    if file { executable(path)?; }
    Ok(path.to_owned())
}

fn executable(path: &Path) -> Result<()> {
    let item = fs::metadata(path)?;
    require(item.len() != 0 && item.permissions().mode() & 0o111 != 0, "empty or non-executable Unix tool")
}

fn tool(root: &Path, record: &Value) -> Result<PathBuf> {
    let path = external(root,field(record,"path")?,true)?;
    require(*record == json!({"path":path,"sha256":hash(&path)?}), "changed or malformed Unix tool pin")?;
    Ok(path)
}

fn reviewed(slot: &Slot, ticket: &Value, request: &Value) -> Result<Tools> {
    require(ticket["slot"] == slot.name &&
        matches!(field(ticket,"phase")?,"empty"|"cache-only"|"missing-archive"), "invalid Unix ticket")?;
    let path = slot.file(".scope.json");
    ordinary(&path,true)?;
    let bytes = fs::read(&path)?;
    let scope_sha = digest(&bytes);
    require(ticket["scopeSha"] == scope_sha, "unapproved Unix tool scope")?;
    let scope: Value = serde_json::from_slice(&bytes)?;
    require(scope["slot"] == slot.name && scope["job"] == ticket["job"] && scope["phase"] == ticket["phase"] &&
        scope.get("privateHelper").is_none(), "wrong Unix slot scope")?;
    let tools = &scope["slotTools"];
    let pin = slot.root.join("tools/pipeline/backends").join(OS).join("toolchain.json");
    ordinary(&pin,true)?;
    let bytes = fs::read(&pin)?;
    let pins: Value = serde_json::from_slice(&bytes)?;
    let mut expected = json!({"schema":1,"slot":slot.name,"job":ticket["job"],"phase":ticket["phase"],
        "ownerRootSha256":slot.registration(ticket)?["ownerRootSha256"],"host":OS,"arch":ARCH,
        "toolchainSha256":digest(&bytes),"xmake":tools["xmake"],"git":tools["git"],"tar":tools["tar"],
        "linker":tools["linker"]});
    if OS == "macos" { expected["sdkRoot"] = tools["sdkRoot"].clone(); }
    require(*tools == expected && pins["Target"] == target()? && request["git"] == tools["git"]["path"] &&
        request["gitSha"] == tools["git"]["sha256"],
        "wrong Unix slot owner, host, toolchain or Git")?;
    let xmake = tool(&slot.root,&tools["xmake"])?;
    require(xmake.file_name().and_then(|s|s.to_str()) == Some("xmake") &&
        request["program"] == tools["xmake"]["path"] && request["programSha"] == tools["xmake"]["sha256"], "unexpected Unix Xmake program")?;
    if OS == "linux" {
        let archive = field(&pins["Archives"]["xmake"],"Sha256")?;
        require(tools["xmake"]["sha256"] == archive.to_ascii_uppercase(), "wrong Linux Xmake archive pin")?;
    }
    for name in ["git","tar"] {
        let program = tool(&slot.root,&tools[name])?;
        require(program.file_name().and_then(|s|s.to_str()) == Some(name),"wrong Unix tool name")?;
    }
    let linker = tool(&slot.root,&tools["linker"])?;
    let sdk = if OS == "macos" { Some(external(&slot.root,field(tools,"sdkRoot")?,false)?) } else { None };
    let cleanup = Scope::read(&slot.ledger,ticket)?;
    require(hash(&path)? == scope_sha && tools["toolchainSha256"] == hash(&pin)? &&
        cleanup.private_helper.is_none(), "Unix slot scope or pins changed")?;
    require(["build/xmake","cache/xmake","cache/xdg","cache/cargo","tools/rust","tools/staging"].iter()
        .all(|dir| cleanup.covers_directory(dir)), "Unix tool output is outside cleanup ownership")?;
    Ok(Tools { scope_sha, linker, sdk })
}

pub(crate) fn bind(slot: &Slot, request: &Value) -> Result<Tools> {
    route(request)?;
    require(slot.xmake == DIRECTORY && request["slot"] == slot.name, "displaced Unix slot driver")?;
    let init = request["action"] == "init";
    let ticket = if init { request["ticket"].clone() } else {
        require(request["action"] == "consume","unavailable Unix driver operation")?;
        let ticket = load(&slot.file(".ticket.json"))?;
        require(ticket["job"] == request["job"] && !exists(&slot.base.join("CANCEL"))?, "inactive Unix step")?;
        slot.registered(&ticket)?;
        ticket
    };
    let tools = reviewed(slot,&ticket,request)?;
    if request.get("log").is_some() || request.get("scopeSha").is_some() {
        require(request["scopeSha"] == tools.scope_sha,"changed Unix step scope")?;
    }
    let id = field(request,"helperId")?;
    require(regex::Regex::new("^[a-f0-9]{32}$")?.is_match(id), "invalid Unix controller identity")?;
    let helper = slot.root.join(".data").join(OS).join("tmp").join(id).join("wreckshop-build-helper");
    require(fs::canonicalize(env::current_exe()?)? == helper && request["helperSha"] == hash(&helper)?,
        "wrong private Unix controller")?;
    executable(&helper)?;
    if !init { require(load(&slot.file(".ticket.json"))? == ticket,"Unix ticket changed")?; }
    Ok(tools)
}

pub(crate) fn git_environment(command: &mut Command, git: &str) -> Result<()> {
    // Init and consume already matched the scope pin. Recovery is limited
    // to the system Git in route() and needs no retained slot tools.
    require(Path::new(git).file_name().and_then(|s|s.to_str()) == Some("git"),"wrong Unix Git")?;
    command.env_clear().env("PATH",PATH).env("LANG","C")
        .env("GIT_CONFIG_GLOBAL","/dev/null").env("GIT_CONFIG_NOSYSTEM","1").env("GIT_TERMINAL_PROMPT","0");
    Ok(())
}

// Seal the installed record, not the bootstrap. The caller still owns the
// active lease. The same check runs again after the child process exits.
pub(crate) fn completion(slot: &Slot, request: &Value, step: &str, receipt: &str) -> Result<Value> {
    let command = slots::selected_command(request)?;
    require(matches!(command,"setup"|"doctor") && step.len()==64 &&
        step.bytes().all(|b| b.is_ascii_hexdigit() && !b.is_ascii_lowercase()),"invalid installation step")?;
    let path = slot.base.join("validation/toolchain").join(command).join(step).join("result.json");
    ordinary(&path,true)?;
    let bytes = fs::read(&path)?;
    let row: Value = serde_json::from_slice(&bytes)?;
    let ticket = load(&slot.file(".ticket.json"))?;
    require(ticket["phase"] != "missing-archive","negative setup cannot issue an installation seal")?;
    let rust = slot.base.join("tools/rust");
    for file in [rust.join("bin/rustc"),rust.join("bin/rustdoc"),rust.join("bin/cargo"),
                 rust.join("lib/rustlib").join(target()?).join("bin/rust-lld")] {
        ordinary(&file,true)?;
        executable(&file)?;
    }
    let fingerprint = digest(format!("{}  rust",hash(&rust.join(".record"))?).as_bytes());
    let pin = slot.root.join("tools/pipeline/backends").join(OS).join("toolchain.json");
    require(digest(&bytes) == receipt && hash(&path)? == receipt && ticket["scopeSha"] == request["scopeSha"] &&
        row == json!({"schema":1,"command":command,"result":"pass","exitCode":0,"slot":slot.name,"job":ticket["job"],
            "phase":ticket["phase"],"ownerRootSha256":slot.registration(&ticket)?["ownerRootSha256"],
            "toolchainSha256":hash(&pin)?,"host":OS,"arch":ARCH,"log":request["log"],"step":step,
            "scopeSha":ticket["scopeSha"],"fingerprint":fingerprint}),"changed Unix installation receipt")?;
    Ok(json!({"step":step,"installSha":receipt}))
}

// The shared driver sets TMP/TEMP/TMPDIR, Xmake cache/config and the active
// lease. Never copy the primary user's environment or add bootstrap folders.
pub(crate) fn environment(command: &mut Command, slot: &Slot, tools: &Tools) -> Result<()> {
    let base = &slot.base;
    for name in ["tmp/home","tmp/config","cache/xdg","cache/cargo"] { mkdir(&base.join(name))?; }
    require(!exists(&base.join("tmp/no-gitconfig"))?, "unreviewed Unix Git configuration")?;
    command.env("PATH",PATH).env("LANG","C").env("HOME",base.join("tmp/home"))
        .env("XDG_CACHE_HOME",base.join("cache/xdg")).env("XDG_CONFIG_HOME",base.join("tmp/config"))
        .env("GIT_CONFIG_NOSYSTEM","1").env("GIT_TERMINAL_PROMPT","0")
        .env("CARGO_HOME",base.join("cache/cargo")).env("CARGO_TARGET_DIR",base.join("build"))
        .env("CARGO_NET_OFFLINE","true").env("CC",&tools.linker);
    if let Some(sdk) = &tools.sdk { command.env("SDKROOT",sdk); }
    Ok(())
}
