use super::*;
use crate::inventory::{survey, Scope, valid_name};
use std::{collections::HashSet, process::Command};
use regex::Regex;

#[derive(Debug)]
struct Retained(Value);

impl std::fmt::Display for Retained {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "retained or unresolved boundaries remain, reservation held: {}", self.0)
    }
}

impl std::error::Error for Retained {}

pub fn valid_label(name: &str) -> Result<()> {
    require(name.len() <= 24 && Regex::new(r"^[a-z][a-z0-9]*(-[a-z0-9]+)*$")?.is_match(name),
        "invalid validation slot label")?;
    require(!matches!(name, "admission" | "lifecycle"), "reserved validation slot label")
}

pub fn budget(tickets: &[Value], floor: u64) -> Result<(u64,u64)> {
    let mut reserve = 0u64;
    let mut threshold = floor;
    for ticket in tickets {
        reserve = reserve.checked_add(ticket["peak"].as_u64().filter(|v| *v > 0).ok_or("invalid peak")?).ok_or("reservation overflow")?;
        threshold = threshold.max(ticket["floor"].as_u64().ok_or("invalid floor")?);
    }
    Ok((reserve,threshold))
}

pub fn capacity(bytes: u64, peak: u64, floor: u64, peers: &[Value]) -> Result<()> {
    let (reserve, threshold) = budget(peers, floor)?;
    require(peak > 0 && bytes as u128 >= peak as u128 + threshold as u128 + reserve as u128,
        "insufficient disk for peak, floor and outstanding reservations")
}

#[derive(Clone)]
pub struct Slot {
    pub root: PathBuf,
    pub ledger: PathBuf,
    pub name: String,
    pub base: PathBuf,
    pub xmake: String,
}

impl Slot {
    pub fn new(root: &Path, name: &str, xmake: &str) -> Result<Self> {
        valid_label(name)?;
        let ledger = root.join(".data/tmp/validation-lifecycle");
        mkdir(&ledger)?;
        Ok(Self { root: root.to_owned(), ledger, name: name.into(),
            base: root.join(".data").join("tmp").join(format!("validation-{name}")), xmake: xmake.into() })
    }

    pub fn file(&self, suffix: &str) -> PathBuf { self.ledger.join(format!("{}{suffix}", self.name)) }

    pub fn tickets(&self) -> Result<Vec<Value>> {
        let mut tickets = vec![];
        for item in fs::read_dir(&self.ledger)? {
            let path = item?.path();
            let name = path.file_name().and_then(|s| s.to_str()).ok_or("invalid ticket name")?;
            let Some(slot) = name.strip_suffix(".ticket.json") else { continue; };
            valid_label(slot)?;
            let ticket = load(&path)?;
            require(ticket["slot"] == slot, "ticket slot mismatch")?;
            require(Regex::new(r"^[a-z][a-z0-9-]{0,23}$")?.is_match(field(&ticket,"job")?), "invalid job key")?;
            budget(std::slice::from_ref(&ticket),0)?;
            let done = self.ledger.join(format!("{slot}.finished.json"));
            if exists(&done)? {
                let record = load(&done)?;
                require(record["slot"] == slot && record["job"] == ticket["job"] && record["status"] == "finished",
                    "malformed finish record")?;
            } else { tickets.push(ticket); }
        }
        Ok(tickets)
    }

    pub(crate) fn registration(&self, ticket: &Value) -> Result<Value> {
        let name = self.root.to_str().ok_or("invalid owner path")?;
        let owner = if cfg!(windows) { name.replace('/',"\\").to_uppercase() } else { name.to_owned() };
        Ok(json!({"slot": self.name, "schema":1, "phase":ticket["phase"], "ownerRootSha256":digest(owner.as_bytes())}))
    }

    pub(crate) fn registered(&self, ticket: &Value) -> Result<()> {
        let path = self.base.join(".validation-slot.json");
        ordinary(&path, true)?;
        require(ticket["slot"] == self.name && matches!(field(ticket,"phase")?,"empty"|"cache-only"|"missing-archive") &&
            fs::metadata(&path)?.len() <= 4096 && load(&path)? == self.registration(ticket)?,
            "wrong slot registration")?;
        Ok(())
    }

    fn vacant(&self) -> Result<()> {
        require(!exists(&self.base)? && !exists(&self.file(".ticket.json"))?, "slot already exists")?;
        for suffix in [".running.json","-terminal.json",".plan.json",".pending.json",".finished.json"] {
            require(!exists(&self.file(suffix))?, "previous slot evidence still present")?;
        }
        Ok(())
    }

    pub fn allocate(&self, ticket: &Value, during_scan: impl FnOnce() -> Result<()>, interrupt: bool) -> Result<()> {
        let _lock = lock(&self.file(".lock"),false)?;
        self.vacant()?;
        require(ticket["slot"] == self.name && matches!(field(ticket,"phase")?,"empty"|"cache-only"|"missing-archive"),
            "invalid allocation request")?;
        let job = field(ticket,"job")?;
        require(Regex::new(r"^[a-z][a-z0-9-]{0,23}$")?.is_match(job), "invalid job key")?;
        let peak = ticket["peak"].as_u64().ok_or("set explicit peak bytes")?;
        let floor = ticket["floor"].as_u64().ok_or("set explicit floor bytes")?;
        let before = survey(&self.root,&self.ledger,&self.tickets()?,None)?;
        during_scan()?;
        // Do source hashing outside the shared admission lock. The same
        // externally approved scope digest is checked again at publication.
        let scope = Scope::read(&self.ledger,ticket)?;
        if scope.private_helper.is_some() { private_image::review(self,ticket,&scope)?; }
        {
            let _admission = lock(&self.ledger.join("admission.lock"),true)?;
            let peers = self.tickets()?;
            require(!peers.iter().any(|t| t["job"] == job), "resolve the previous slot for this job")?;
            survey(&self.root,&self.ledger,&peers,Some(&before))
                .map_err(|e| format!("unresolved engine build locations before admission: {e}"))?;
            capacity(free(&self.ledger)?,peak,floor,&peers)?;
            Scope::read(&self.ledger,ticket)?;
            self.vacant().map_err(|e| format!("slot changed before admission: {e}"))?;
            publish(&self.file(".ticket.json"),ticket)?;
        }
        require(!interrupt, "registration interrupted")?;
        fresh(&self.base)?;
        publish(&self.base.join(".validation-slot.json"), &self.registration(ticket)?)
    }

    pub fn selected(&self, job: &str, command: &str, last: bool,
                    action: impl FnOnce(&Path) -> Result<i32>) -> Result<i32> {
        let ticket = load(&self.file(".ticket.json"))?;
        self.selected_with(job,command,field(&ticket,"scopeSha")?,last,|| Ok(()),action).map(|(exit,_)|exit)
    }

    pub(crate) fn active(&self, job: &str, scope_sha: &str) -> Result<Value> {
        let ticket = load(&self.file(".ticket.json"))?;
        require(ticket["job"] == job && ticket["scopeSha"] == scope_sha, "wrong active job or scope")?;
        self.registered(&ticket)?;
        require(!exists(&self.base.join("CANCEL"))?, "cancelled validation slot")?;
        for suffix in ["-terminal.json",".plan.json",".pending.json",".finished.json"] {
            require(!exists(&self.file(suffix))?, "slot teardown started or finished")?;
        }
        Ok(ticket)
    }

    pub(crate) fn selected_with(&self, job: &str, command: &str, scope_sha: &str, last: bool, check: impl FnOnce() -> Result<()>,
                     action: impl FnOnce(&Path) -> Result<i32>) -> Result<(i32,Option<Value>)> {
        let _lock = lock(&self.file(".lock"),false)?;
        let ticket = self.active(job,scope_sha)?;
        check()?;
        private_image::preflight(self,job,command)?;
        self.consume(job,scope_sha,ticket,last,action)
    }

    // The selected owner holds the same lock from preflight through teardown.
    fn consume(&self, job: &str, scope_sha: &str, ticket: Value, last: bool,
               action: impl FnOnce(&Path) -> Result<i32>) -> Result<(i32,Option<Value>)> {
        Scope::read(&self.ledger,&ticket)?;
        require(!exists(&self.file(".running.json"))?, "slot already running")?;
        {
            let _admission = lock(&self.ledger.join("admission.lock"),true)?;
            let mut peers = self.tickets()?;
            peers.retain(|t| t["slot"] != self.name);
            capacity(free(&self.ledger)?,ticket["peak"].as_u64().ok_or("invalid peak")?,
                ticket["floor"].as_u64().ok_or("invalid floor")?,&peers)?;
        }
        let name = format!("{}-step-{}.log",self.name,nonce());
        let log = self.ledger.join(&name);
        let running = self.file(".running.json");
        require(self.active(job,scope_sha)? == ticket, "slot ticket changed before consumption")?;
        Scope::read(&self.ledger,&ticket)?;
        publish(&running,&json!({"slot":self.name,"job":job,"log":name}))?;
        fs::File::create_new(&log)?;
        let result = action(&log);
        let code = result.as_ref().copied().unwrap_or(1);
        if last || code != 0 {
            let outcome = if code == 0 { "passed" } else { "failed" };
            publish(&self.file("-terminal.json"), &json!({"slot":self.name,"job":job,"outcome":outcome,
                "exit":code, "lastConsumerExited":true,"log":name,"logSha":hash(&log)?}))?;
        }
        ordinary(&running,true)?;
        fs::remove_file(running)?;
        let teardown = if last || code != 0 {
            match self.finish(&ticket,None) {
                Ok(record) => Some(record),
                Err(error) if code == 0 => return Err(error),
                Err(error) => {
                    eprintln!("Teardown remains pending: {error}");
                    Some(error.downcast_ref::<Retained>().map(|held| held.0.clone())
                        .unwrap_or_else(|| json!({"status":"held"})))
                }
            }
        } else { None };
        result.map(|exit|(exit,teardown))
    }

    pub fn recover(&self, approved: &str, plan: Option<&str>) -> Result<Value> {
        let _lock = lock(&self.file(".lock"),false)?;
        let ticket = load(&self.file(".ticket.json"))?;
        require(ticket["slot"] == self.name && ticket["scopeSha"] == approved, "recovery requires released scope SHA")?;
        let scope = Scope::read(&self.ledger, &ticket)?;
        require(!exists(&self.file(".finished.json"))?, "slot already finished")?;
        if !exists(&self.base.join(".validation-slot.json"))? {
            if exists(&self.base)? {
                ordinary(&self.base,false)?;
                require(fs::read_dir(&self.base)?.next().is_none(), "unregistered slot has contents")?;
            }
            require(!scope.preview && plan.is_none() && !exists(&self.file(".pending.json"))? &&
                !exists(&self.file(".plan.json"))? && !exists(&self.file("-terminal.json"))? &&
                !exists(&self.file(".running.json"))?, "registration recovery held")?;
            let done = json!({"slot":self.name,"job":ticket["job"],"status":"finished","outcome":"unregistered","logicalBytesThisAttempt":0});
            publish(&self.file(".finished.json"),&done)?;
            return Ok(done);
        }
        self.registered(&ticket)?;
        let terminal = self.file("-terminal.json");
        if !exists(&terminal)? {
            require(plan.is_none(), "incomplete terminal record")?;
            let running = self.file(".running.json");
            let mut log = Value::Null;
            let mut log_sha = Value::Null;
            if exists(&running)? {
                let step = load(&running)?;
                let name = field(&step,"log")?;
                require(step["slot"] == self.name && step["job"] == ticket["job"] &&
                    Regex::new(&format!(r"^{}-step-[0-9a-f]{{32}}\.log$",self.name))?.is_match(name),
                    "wrong interrupted step record")?;
                let path = self.ledger.join(name);
                if exists(&path)? { log_sha = json!(hash(&path)?); }
                log = json!(name);
            }
            publish(&terminal,&json!({"slot":self.name,"job":ticket["job"],"outcome":"interrupted",
                "exit":null,"lastConsumerExited":true,"log":log,"logSha":log_sha}))?;
        }
        self.finish(&ticket,plan)
    }

    fn finish(&self, ticket: &Value, approved: Option<&str>) -> Result<Value> {
        self.registered(ticket)?;
        let scope = Scope::read(&self.ledger,ticket)?;
        let terminal = self.file("-terminal.json");
        let terminal_sha = hash(&terminal)?;
        let receipt = load(&terminal)?;
        require(receipt["slot"] == self.name && receipt["job"] == ticket["job"] &&
            receipt["lastConsumerExited"] == true && matches!(field(&receipt,"outcome")?,"passed"|"failed"|"interrupted"),
            "unresolved last consumer or diagnostics")?;
        let plan_path = self.file(".plan.json");
        let pending = self.file(".pending.json");
        let resume = exists(&pending)?;
        let mut fresh_sha = None;
        if !exists(&plan_path)? {
            require(approved.is_none() && !resume, "approved plan missing")?;
            let mut files = vec![];
            for item in scope.rows(&self.base)? {
                if item["kind"] == "owned-file" {
                    let path = field(&item,"relative")?;
                    require(valid_name(&self.root,path,&self.xmake)?, "unsafe cleanup path")?;
                    files.push(json!({"path":path,"sha256":hash(&self.base.join(path))?,"bytes":item["bytes"]}));
                }
            }
            files.sort_by(|a,b| a["path"].as_str().cmp(&b["path"].as_str()));
            let proposed = json!({"slot":self.name,"job":ticket["job"],"phase":ticket["phase"],
                "scopeSha":ticket["scopeSha"],"terminalSha":terminal_sha,
                "ownerRootSha256":self.registration(ticket)?["ownerRootSha256"],
                "outcome":receipt["outcome"],"diagnostics":format!("{}-terminal.json",self.name),"files":files});
            fresh_sha = Some(digest(&serde_json::to_vec_pretty(&proposed)?));
            publish(&plan_path,&proposed)?;
        }
        ordinary(&plan_path,true)?;
        let raw = fs::read(&plan_path)?;
        let sha = digest(&raw);
        require(fresh_sha.as_ref().is_none_or(|v| v == &sha) && approved.is_none_or(|v| v == sha),
            "plan digest differs")?;
        if scope.preview {
            require(approved.is_none(), "destructive teardown disabled")?;
            eprintln!("Teardown held in preview: {} plan {sha}",self.name);
            return Ok(json!({"status":"preview","planSha":sha}));
        }
        let plan: Value = serde_json::from_slice(&raw)?;
        require(plan["slot"] == self.name && plan["job"] == ticket["job"] && plan["phase"] == ticket["phase"] &&
            plan["outcome"] == receipt["outcome"] && plan["diagnostics"] == format!("{}-terminal.json",self.name),
            "invalid last-consumer plan")?;
        if scope.review_plan || ["scopeSha","terminalSha","ownerRootSha256"].iter().any(|key| plan.get(*key).is_some()) {
            require(plan["scopeSha"] == ticket["scopeSha"] && plan["terminalSha"] == terminal_sha &&
                plan["ownerRootSha256"] == self.registration(ticket)?["ownerRootSha256"],
                "cleanup plan is not bound to this scope, terminal and owner")?;
        }
        if resume { require(load(&pending)?["planSha"] == sha, "interrupted teardown requires exact approved plan")?; }
        // Only a fresh plan in this invocation inherits the scope's explicit
        // automatic apply policy. A saved plan or pending marker is evidence,
        // never independent approval, even after a restart.
        if approved.is_none() && (scope.review_plan || fresh_sha.is_none() || resume) {
            eprintln!("Teardown awaiting independent plan approval: {} plan {sha}",self.name);
            return Ok(json!({"status":"awaiting-plan-approval","slot":self.name,"job":ticket["job"],
                "scopeSha":ticket["scopeSha"],"planSha":sha,"outcome":receipt["outcome"]}));
        }
        let mut names = HashSet::new();
        let mut todo = vec![];
        let verify = |file: &Path, item: &Value| -> Result<()> {
            ordinary(file,true)?;
            require(fs::metadata(file)?.len() == item["bytes"].as_u64().ok_or("invalid cleanup size")? &&
                hash(file)? == field(item,"sha256")?, "cleanup input changed")
        };
        let valid_hash = Regex::new("^[A-F0-9]{64}$")?;
        for item in plan["files"].as_array().ok_or("missing cleanup files")? {
            let name = field(item,"path")?;
            require(valid_name(&self.root,name,&self.xmake)? && names.insert(scope.key(name)) && scope.owned(name) &&
                valid_hash.is_match(field(item,"sha256")?) && item["bytes"].is_u64(),
                "unsafe or duplicate cleanup row")?;
            let file = self.base.join(name);
            ordinary(file.parent().ok_or("missing cleanup parent")?,false)?;
            if resume && !exists(&file)? { continue; }
            verify(&file,item)?;
            todo.push((file,item));
        }
        let current = scope.rows(&self.base)?.into_iter()
            .filter(|row| row["kind"] == "owned-file")
            .map(|row| self.base.join(row["relative"].as_str().unwrap_or_default()))
            .collect::<HashSet<_>>();
        require(current.len() == todo.len() && todo.iter().all(|(file,_)| current.contains(file)),
            "cleanup inventory differs from plan")?;
        self.registered(ticket)?;
        require(load(&self.file(".ticket.json"))? == *ticket && hash(&plan_path)? == sha &&
            hash(&terminal)? == terminal_sha && !exists(&self.file(".finished.json"))?,
            "cleanup ownership or proposal changed")?;
        Scope::read(&self.ledger,ticket)?;
        let before = free(&self.base)?;
        if !resume { publish(&pending,&json!({"planSha":sha,"freeBefore":before}))?; }
        let mut removed = 0u64;
        for (file,item) in todo {
            verify(&file,item)?;
            fs::remove_file(&file)?;
            require(!exists(&file)?, "cleanup input remains")?;
            removed += item["bytes"].as_u64().ok_or("bad cleanup length")?;
        }
        let after = free(&self.base)?;
        let left = scope.rows(&self.base)?;
        let kept = left.iter().filter(|v| v["kind"] == "owned-file").collect::<Vec<_>>();
        let size: u64 = kept.iter().filter_map(|v| v["bytes"].as_u64()).sum();
        let mut result = json!({"slot":self.name,"job":ticket["job"],"status":"finished","planSha":sha,
            "outcome":plan["outcome"],"verifiedLeftoverFiles":kept.len(),"verifiedLeftoverBytes":size,
            "logicalBytesThisAttempt":removed,"freeBefore":before,"freeAfter":after,"volumeDelta":after as i64 - before as i64});
        if !left.is_empty() {
            result["status"] = json!("retained-hold");
            result["exceptions"] = json!(left);
            let path = self.file(&format!(".exceptions.{}.json",nonce()));
            publish(&path,&result)?;
            return Err(Retained(json!({"status":"retained-hold","slot":self.name,"job":ticket["job"],
                "exit":receipt["exit"],"planSha":sha,"exceptionPath":path})).into());
        }
        publish(&self.file(".finished.json"),&result)?;
        Ok(result)
    }
}

pub(crate) fn verify_main(root: &Path, git: &str) -> Result<()> {
    require(Path::new(git).is_absolute(), "an absolute Git executable is required")?;
    for args in [["rev-parse","--show-toplevel"],["symbolic-ref","HEAD"]] {
        let mut query = Command::new(git);
        #[cfg(unix)]
        unix_driver::git_environment(&mut query,git)?;
        let git = query.arg("--no-optional-locks").args(args).current_dir(root).output()?;
        let text = String::from_utf8(git.stdout)?;
        let matches = if args[0] == "rev-parse" { Path::new(text.trim()) == root } else { text.trim() == "refs/heads/main" };
        require(git.status.success() && matches, "validation requires its owning main checkout")?;
    }
    Ok(())
}

pub fn command(root: &Path, request: &Value) -> Result<Value> {
    let action = field(request,"action")?;
    let name = field(request,"slot")?;
    valid_label(name)?;
    if matches!(action,"recover"|"complete") { field(request,"scopeSha")?; }
    #[cfg(unix)]
    unix_driver::parent(request)?;
    #[cfg(windows)]
    {
        let git = field(request,"git")?;
        require(hash(Path::new(git))? == field(request,"gitSha")?, "selected Git changed")?;
        verify_main(root,git)?;
    }
    let slot = Slot::new(root,name,field(request,"xmake_directory")?)?;
    #[cfg(unix)]
    let pinned = {
        let mut pinned = request.clone();
        if matches!(action,"init"|"consume") {
            pinned["scopeSha"] = json!(unix_driver::bind(&slot,request)?.scope_sha);
        }
        verify_main(root,field(request,"git")?)?;
        pinned
    };
    #[cfg(unix)]
    let request = &pinned;
    match action {
        "init" => {
            slot.allocate(&request["ticket"], || {
                #[cfg(unix)]
                unix_driver::bind(&slot,request)?;
                Ok(())
            }, false)?;
            Ok(json!({"slot":name,"status":"allocated","data":slot.base}))
        }
        "recover" | "complete" => {
            let plan = if action == "complete" { Some(field(request,"planSha")?) } else { None };
            slot.recover(field(request,"scopeSha")?,plan)
        }
        "consume" => {
            let job = field(request,"job")?;
            let program = Path::new(field(request,"program")?);
            require(program.is_absolute() && program.file_stem().and_then(|v|v.to_str()) == Some("xmake"),
                "selected workflow needs its Xmake driver")?;
            let command = selected_command(request)?;
            require(field(request,"task")? == "ws-slot","unsupported selected-slot driver")?;
            for name in ["tools","tools/bin","build","build/xmake","tmp","tmp/run-claims","cache","cache/downloads",
                "cache/cargo","cache/cargo/registry","cache/cargo/git","cache/xmake","cache/zig","cache/zig/global",
                "cache/zig/local","cache/dotnet","cache/nuget","cache/nuget/packages","cache/nuget/http",
                "cache/nuget/plugins","logs","testing","validation","exports"] {
                let mut path = slot.base.clone();
                for part in name.split('/') {
                    path.push(part);
                    if !exists(&path)? { break; }
                    ordinary(&path,false)?;
                }
            }
            let launch = |log: &Path| driver::launch(&slot,request,log);
            let (code,teardown) = slot.selected_with(job,command,field(request,"scopeSha")?,request["last"] == true,|| {
                #[cfg(unix)]
                unix_driver::bind(&slot,request)?;
                Ok(())
            },launch)?;
            let mut record = json!({"slot":name,"exit":code,"status":if code == 0 {"pass"} else {"fail"}});
            if let Some(cleanup) = teardown { record["teardown"] = cleanup; }
            Ok(record)
        }
        _ => Err("unknown slot action".into())
    }
}

pub(crate) fn selected_command(request: &Value) -> Result<&str> {
    let argv = request["argv"].as_array().ok_or("missing selected command")?.iter()
        .map(|v| v.as_str().ok_or("invalid argument")).collect::<std::result::Result<Vec<_>,_>>()?;
    let command = validate_arguments(&argv)?;
    if command == "test-live-fixtures" {
        require(cfg!(all(windows, target_arch = "x86_64")) && request["offline"] == true,
            "selected fixtures require offline Windows x64")?;
    }
    if matches!(command,"build"|"test") {
        require(request["offline"] == true,"selected workspace packaging requires offline mode")?;
    }
    Ok(command)
}

pub fn validate_arguments<'a>(args: &[&'a str]) -> Result<&'a str> {
    if args == ["--offline", "test-live-fixtures"] {
        return Ok(args[1]);
    }
    let mut positional = vec![];
    let mut iter = args.iter().copied();
    while let Some(arg) = iter.next() {
        match arg {
            "--offline" | "--rebuild" => (),
            "--language" | "--label" | "--keep" => {
                require(iter.next().is_some_and(|v| !v.is_empty() && !v.starts_with('-')), "missing validation option")?;
            }
            _ if arg.starts_with('-') => require(Regex::new(r"^--(language|label|keep)=.+$")?.is_match(arg),
                "unsupported validation option")?,
            _ => positional.push(arg),
        }
    }
    require(matches!(positional.as_slice(), ["setup"|"doctor"|"layout"|"build"|"test"|"catalog"|"check"|"check-addon"|"startup"] |
        ["catalog"|"check-addon"|"startup",_]), "unsupported validation command")?;
    Ok(positional[0])
}
