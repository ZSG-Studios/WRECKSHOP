//! The owner keeps the slot lock across the child Xmake task. The task has
//! one normalized argument list, bound to a single use of its recorded step.
use super::*;
use crate::{slots::Slot, inventory::Scope};
#[cfg(unix)]
use crate::unix_driver::bind;
use std::process::Command;

pub(crate) fn names(log: &Path) -> [PathBuf; 3] {
    ["request","started","finished"].map(|kind| log.with_extension(format!("log.{kind}.json")))
}

#[cfg(windows)]
fn bind(slot: &Slot, request: &Value) -> Result<()> {
    let ticket = slot.active(field(request,"job")?,field(request,"scopeSha")?)?;
    Scope::read(&slot.ledger,&ticket)?;
    require(hash(Path::new(field(request,"git")?))? == field(request,"gitSha")?, "selected Git changed")?;
    let packages = load(&slot.root.join("tools/pipeline/backends/windows/packages.json"))?;
    let pin = &packages["xmake"];
    let folder = field(pin,"Directory")?;
    require(folder==slot.xmake && field(pin,"Probe")?=="xmake/xmake.exe", "unexpected Xmake pin")?;
    let program = slot.root.join(".data/tools").join(folder).join(field(pin,"Probe")?);
    let id = field(request,"helperId")?;
    require(regex::Regex::new(r"^[a-f0-9]{32}$")?.is_match(id), "invalid private helper identity")?;
    let helper = slot.root.join(".data/tmp").join(id).join("wreckshop-build-helper.exe");
    require(Path::new(field(request,"program")?)==program &&
        hash(&program)? == field(request,"programSha")? &&
        dunce::canonicalize(env::current_exe()?)? == helper &&
        hash(&helper)? == field(request,"helperSha")?, "selected driver identity changed")
}

pub(crate) fn relocate(root: &Path, data: &Path, path: &Path) -> PathBuf {
    match path.strip_prefix(root.join(".data")) {
        Ok(relative) => data.join(relative),
        Err(_) => path.to_owned()
    }
}

pub fn launch(slot: &Slot, request: &Value, log: &Path) -> Result<i32> {
    #[cfg(windows)]
    bind(slot, request)?;
    #[cfg(unix)]
    let tools = bind(slot,request)?;
    let data = &slot.base;
    for item in ["tmp","cache/xmake","build/xmake"] { mkdir(&data.join(item))?; }
    let [file,started,finished] = names(log);
    let mut context = request.clone();
    context["log"] = json!(log.file_name().and_then(|s|s.to_str()).ok_or("invalid log")?);
    context["data"] = json!(data);
    let mut command = Command::new(field(request,"program")?);
    command.current_dir(&slot.root).env_clear().args(["ws-slot","-P"]).arg(&slot.root);
    #[cfg(unix)]
    {
        unix_driver::environment(&mut command,slot,&tools)?;
    }
    // The Windows backend supplies a sterile environment with tool roots
    // that must be relocated as well as writable outputs.
    #[cfg(windows)]
    for (key,value) in env::vars_os() {
        let name = key.to_str().ok_or("invalid environment name")?;
        if name.starts_with("WRECKSHOP_VALIDATION_") || name.starts_with("WRECKSHOP_FIXTURE_") {
            return Err("nested selected environment".into());
        }
        if name.eq_ignore_ascii_case("PATH") {
            let paths = env::split_paths(&value).map(|p| relocate(&slot.root,data,&p));
            command.env(&key,env::join_paths(paths)?);
        } else if Path::new(&value).is_absolute() {
            command.env(&key,relocate(&slot.root,data,Path::new(&value)));
        } else { command.env(&key,value); }
    }
    for arg in request["argv"].as_array().ok_or("missing selected arguments")? {
        command.arg(arg.as_str().ok_or("invalid selected argument")?);
    }
    publish(&file,&context)?;
    let sha = hash(&file)?;
    let output = fs::OpenOptions::new().append(true).open(log)?;
    let status = command.env("WRECKSHOP_VALIDATION_SLOT",&slot.name)
        .env("WRECKSHOP_VALIDATION_JOB",field(request,"job")?)
        .env("WRECKSHOP_VALIDATION_DATA",data)
        .env("WRECKSHOP_VALIDATION_STEP",&sha)
        .env("XMAKE_GLOBALDIR",data.join("cache/xmake"))
        .env("XMAKE_CONFIGDIR",data.join("build/xmake"))
        .env("TMP",data.join("tmp")).env("TMPDIR",data.join("tmp")).env("TEMP",data.join("tmp"))
        .env("GIT_CONFIG_GLOBAL",data.join("tmp/no-gitconfig"))
        .env("NUGET_SCRATCH",data.join("tmp")).env("ZIG_LOCAL_CACHE_DIR",data.join("cache/zig/local"))
        .stdin(std::process::Stdio::null()).stdout(output.try_clone()?).stderr(output).status()?;
    if !status.success() { return Ok(status.code().unwrap_or(1)); }
    #[cfg(windows)]
    bind(slot,request)?;
    #[cfg(unix)]
    bind(slot,&context)?;
    require(hash(&file)?==sha && load(&started)?["step"]==sha && load(&finished)?["step"]==sha,
        "missing isolated Xmake completion")?;
    #[cfg(unix)]
    {
        let seal = load(&finished)?;
        require(seal == unix_driver::completion(slot,&context,&sha,field(&seal,"installSha")?)?,
            "unsealed Unix installation")?;
    }
    Ok(0)
}

pub fn step(root: &Path, spec: &Value) -> Result<Value> {
    let name = env::var("WRECKSHOP_VALIDATION_SLOT")?;
    let job = env::var("WRECKSHOP_VALIDATION_JOB")?;
    let sha = env::var("WRECKSHOP_VALIDATION_STEP")?;
    slots::valid_label(&name)?;
    ordinary(&root.join(".data/tmp/validation-lifecycle"),false)?;
    #[cfg(windows)]
    let slot = {
        let pins = load(&root.join("tools/pipeline/backends/windows/packages.json"))?;
        Slot::new(root,&name,field(&pins["xmake"],"Directory")?)?
    };
    #[cfg(unix)]
    let slot = Slot::new(root,&name,unix_driver::DIRECTORY)?;
    require(PathBuf::from(env::var_os("WRECKSHOP_VALIDATION_DATA").ok_or("missing data")?)==slot.base,
        "wrong selected data root")?;
    let owner = slot.file(".lock");
    ordinary(&owner,true)?;
    let file = fs::OpenOptions::new().read(true).write(true).open(owner)?;
    require(matches!(file.try_lock(),Err(fs::TryLockError::WouldBlock)), "no active slot owner")?;
    let running = load(&slot.file(".running.json"))?;
    let log = field(&running,"log")?;
    require(running["slot"]==name && running["job"]==job &&
        regex::Regex::new(&format!(r"^{name}-step-[0-9a-f]{{32}}\.log$"))?.is_match(log), "wrong active step")?;
    let [request,started,finished] = names(&slot.ledger.join(log));
    ordinary(&request,true)?;
    let bytes = fs::read(&request)?;
    let context: Value = serde_json::from_slice(&bytes)?;
    require(digest(&bytes)==sha && context["slot"]==name && context["job"]==job &&
        context["log"]==log && context["task"]=="ws-slot" && context["action"]=="consume" &&
        context["data"]==json!(slot.base), "unbound selected request")?;
    bind(&slot,&context)?;
    slots::verify_main(root,field(&context,"git")?)?;
    let ticket = slot.active(&job,field(&context,"scopeSha")?)?;
    let scope = Scope::read(&slot.ledger,&ticket)?;
    let command = slots::selected_command(&context)?;
    let marker = json!({"step":sha});
    match field(spec,"operation")? {
        "begin" => {
            require(private_image::check(&slot,&ticket,&scope,command,None)?.is_none(),
                "unexpected seal during selected start")?;
            let mut claim = fs::File::create_new(started)?;
            use std::io::Write;
            claim.write_all(&serde_json::to_vec(&marker)?)?;
            claim.sync_all()?;
            Ok(context)
        }
        "test-image" => {
            require(command == "test" && load(&started)? == marker && !exists(&finished)?,
                "inactive selected workspace test")?;
            private_image::staged(&slot,&ticket,&scope)
        }
        "finish" => {
            require(load(&started)?==marker && !exists(&finished)?, "missing or completed selected step")?;
            #[cfg(windows)]
            let marker = {
                let finish = private_image::Completion { log, step: &sha, spec };
                private_image::check(&slot,&ticket,&scope,command,Some(finish))?.unwrap_or(marker)
            };
            #[cfg(unix)]
            let marker = unix_driver::completion(&slot,&context,&sha,field(spec,"installSha")?)?;
            publish(&finished,&marker)?;
            Ok(marker)
        }
        _ => Err("invalid driver operation".into())
    }
}
