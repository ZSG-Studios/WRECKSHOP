use super::*;
use crate::{inventory::{valid_name, survey, retained}, slots::{Slot, capacity, budget, validate_arguments}};

#[cfg(windows)]
fn windows_fixture_junction_target(link: &Path, target: &Path) -> Result<()> {
    use std::os::windows::ffi::OsStrExt;
    use windows_sys::Win32::{
        Foundation::INVALID_HANDLE_VALUE,
        Storage::FileSystem::{FindClose, FindFirstFileW, WIN32_FIND_DATAW},
    };

    const IO_REPARSE_TAG_MOUNT_POINT: u32 = 0xA000_0003;
    const DIRECTORY_REPARSE_ATTRIBUTES: u32 = 0x10 | 0x400;
    let wide: Vec<u16> = link.as_os_str().encode_wide().chain([0]).collect();
    let mut data = std::mem::MaybeUninit::<WIN32_FIND_DATAW>::uninit();
    // FindFirstFileW reports the fixture leaf's attributes and tag without following it.
    let handle = unsafe { FindFirstFileW(wide.as_ptr(), data.as_mut_ptr()) };
    if handle == INVALID_HANDLE_VALUE {
        return Err(std::io::Error::last_os_error().into());
    }
    if unsafe { FindClose(handle) } == 0 {
        return Err(std::io::Error::last_os_error().into());
    }
    let data = unsafe { data.assume_init() };
    require(
        data.dwFileAttributes & DIRECTORY_REPARSE_ATTRIBUTES == DIRECTORY_REPARSE_ATTRIBUTES
            && data.dwReserved0 == IO_REPARSE_TAG_MOUNT_POINT,
        "expected actual directory junction",
    )?;
    let actual = fs::read_link(link)?;
    require(dunce::simplified(&actual) == target, "fixture junction target changed")?;
    ordinary(target, false)
}

#[cfg(windows)]
fn create_windows_fixture_junction(link: &Path, target: &Path) -> Result<()> {
    use std::os::windows::{ffi::OsStringExt, fs::MetadataExt, process::CommandExt};
    use std::path::{Component, Prefix};
    use std::process::{Command, Stdio};

    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetSystemDirectoryW(buffer: *mut u16, size: u32) -> u32;
    }

    fn junction_argument(value: &Path) -> Result<&str> {
        let drive = matches!(value.components().next(), Some(Component::Prefix(part))
            if matches!(part.kind(), Prefix::Disk(_)));
        let argument = value.to_str().ok_or("non-Unicode junction fixture path")?;
        require(
            drive && value.is_absolute()
                && !value.components().any(|part| matches!(part, Component::ParentDir))
                && !argument.chars().any(|ch| ch.is_control() || "%!&|^<>\"()".contains(ch))
                && argument.encode_utf16().count() < 260,
            "unsupported junction fixture path",
        )?;
        Ok(argument)
    }

    let link_arg = junction_argument(link)?;
    let target_arg = junction_argument(target)?;
    ordinary(link.parent().ok_or("missing junction parent")?, false)?;
    ordinary(target, false)?;
    require(!exists(link)?, "fixture junction path already exists")?;

    let mut buffer = [0u16; 260];
    // The buffer is writable for the declared capacity, including its terminator.
    let length = unsafe { GetSystemDirectoryW(buffer.as_mut_ptr(), buffer.len() as u32) } as usize;
    require(length > 0 && length < buffer.len(), "Windows system directory unavailable")?;
    let system = PathBuf::from(std::ffi::OsString::from_wide(&buffer[..length]));
    junction_argument(&system)?;
    ordinary(&system, false)?;
    let cmd = system.join("cmd.exe");
    let metadata = fs::symlink_metadata(&cmd)?;
    require(metadata.is_file() && metadata.file_attributes() & 0x400 == 0, "invalid Windows command provider")?;
    let status = Command::new(cmd)
        .args(["/D", "/V:OFF", "/C"])
        .raw_arg(format!("mklink /J \"{link_arg}\" \"{target_arg}\""))
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()?;
    require(status.success(), "Windows fixture junction creation failed")?;
    windows_fixture_junction_target(link, target)
}

fn refused<T>(value: Result<T>, text: &str) -> Result<()> {
    match value {
        Err(e) if e.to_string().contains(text) => Ok(()),
        Err(e) => Err(format!("expected {text}, observed {e}").into()),
        Ok(_) => Err(format!("accepted instead of refusing {text}").into())
    }
}

fn ticket(slot: &Slot, job: &str, phase: &str, mode: &str, roots: &[&str], keep: &[&str]) -> Result<Value> {
    scoped_ticket(slot,json!({"slot":slot.name,"job":job,"phase":phase,"mode":mode,"roots":roots,"retain":keep}))
}

fn scoped_ticket(slot: &Slot, scope: Value) -> Result<Value> {
    let file = slot.file(".scope.json");
    publish(&file,&scope)?;
    Ok(json!({"slot":slot.name,"job":scope["job"],"phase":scope["phase"],"scopeSha":hash(&file)?,"peak":1024,"floor":0}))
}

fn request(slot: &Slot, job: &str, phase: &str) -> Result<Value> {
    ticket(slot, job, phase, "apply", &["build/owned","cache"], &[])
}

fn start(slot: &Slot, job: &str, phase: &str) -> Result<Value> {
    let record = request(slot,job,phase)?;
    slot.allocate(&record,|| Ok(()),false)?;
    Ok(record)
}

fn step(slot: &Slot, last: bool, code: i32, foreign: bool) -> Result<i32> {
    let record = load(&slot.file(".ticket.json"))?;
    let (exit, cleanup) = slot.selected_with(field(&record,"job")?,"setup",field(&record,"scopeSha")?,last,|| Ok(()),|log| {
        mkdir(&slot.base.join("build/owned"))?;
        mkdir(&slot.base.join("logs"))?;
        fs::write(slot.base.join("build/owned/generated.bin"), b"test bytes")?;
        fs::write(slot.base.join("logs/retained.log"), b"retained")?;
        if foreign { fs::write(slot.base.join("build/unowned.bin"),b"unchanged")?; }
        fs::write(log,format!("fixture consumer exit {code}"))?;
        Ok(code)
    })?;
    if foreign {
        let held = cleanup.ok_or("missing held teardown")?;
        let path = Path::new(field(&held,"exceptionPath")?);
        require(path.parent() == Some(slot.ledger.as_path()) && held["exit"] == exit &&
            held["status"] == "retained-hold" && held["planSha"] == hash(&slot.file(".plan.json"))? &&
            load(path)?["planSha"] == held["planSha"], "lost retained teardown evidence")?;
    }
    Ok(exit)
}

fn approval_fixture(root: &Path, pin: &str, name: &str, review: bool) -> Result<(Slot,String)> {
    let dir = root.join(name);
    fresh(&dir)?;
    let slot = Slot::new(&dir,"review",pin)?;
    let mut scope = json!({"slot":slot.name,"job":"review-job","phase":"empty","mode":"apply",
        "roots":["build/owned","cache"],"retain":[]});
    if review { scope["requirePlanApproval"] = json!(true); }
    let ticket = scoped_ticket(&slot,scope)?;
    slot.allocate(&ticket,|| Ok(()),false)?;
    Ok((slot,field(&ticket,"scopeSha")?.to_owned()))
}

fn held(slot: &Slot, remaining: &Path, bytes: &[u8], pending: bool) -> Result<()> {
    require(fs::read(remaining)? == bytes && fs::read(slot.base.join("logs/retained.log"))? == b"retained" &&
        !exists(&slot.file(".finished.json"))? && exists(&slot.file(".pending.json"))? == pending &&
        slot.tickets()? == [load(&slot.file(".ticket.json"))?], "held cleanup changed data or released its reservation")
}

fn awaiting(slot: &Slot, scope: &str) -> Result<String> {
    let status = slot.recover(scope,None)?;
    let sha = hash(&slot.file(".plan.json"))?;
    require(status["status"] == "awaiting-plan-approval" && status["planSha"] == sha.as_str() &&
        status["scopeSha"] == scope && !exists(&slot.file(".finished.json"))?, "missing independent plan approval hold")?;
    Ok(sha)
}

fn complete(slot: &Slot, scope: &str, sha: &str, outcome: &str, bytes: u64) -> Result<()> {
    let done = slot.recover(scope,Some(sha))?;
    require(done["status"] == "finished" && done["planSha"] == sha && done["outcome"] == outcome &&
        done["logicalBytesThisAttempt"] == bytes && done["verifiedLeftoverFiles"] == 0 &&
        load(&slot.file(".finished.json"))? == done && slot.tickets()?.is_empty() &&
        !exists(&slot.base.join("build/owned/generated.bin"))? && !exists(&slot.base.join("cache/second.bin"))? &&
        fs::read(slot.base.join("logs/retained.log"))? == b"retained", "wrong exact-plan completion")
}

fn reviewed_consumers(root: &Path, pin: &str) -> Result<()> {
    for (outcome,last,code) in [("passed",true,0),("failed",false,7)] {
        let (slot,scope) = approval_fixture(root,pin,outcome,true)?;
        require(step(&slot,last,code,false)? == code,"approval hold changed consumer exit")?;
        let generated = slot.base.join("build/owned/generated.bin");
        let terminal = load(&slot.file("-terminal.json"))?;
        let plan = slot.file(".plan.json");
        let sha = hash(&plan)?;
        require(terminal["outcome"] == outcome && terminal["exit"] == code,"lost reviewed consumer outcome")?;
        held(&slot,&generated,b"test bytes",false)?;
        require(awaiting(&slot,&scope)? == sha,"ordinary recovery changed plan")?;
        let mismatch = digest(b"wrong plan");
        for wrong in ["",mismatch.as_str()] {
            refused(slot.recover(&scope,Some(wrong)),"plan digest differs")?;
            held(&slot,&generated,b"test bytes",false)?;
        }
        complete(&slot,&scope,&sha,outcome,10)?;
    }
    Ok(())
}

fn changed_inputs(root: &Path, pin: &str) -> Result<()> {
    let (slot,scope) = approval_fixture(root,pin,"changed",true)?;
    mkdir(&slot.base.join("cache"))?;
    let generated = slot.base.join("build/owned/generated.bin");
    let second = slot.base.join("cache/second.bin");
    fs::write(&second,b"same")?;
    step(&slot,true,0,false)?;
    let plan = slot.file(".plan.json");
    let sha = hash(&plan)?;
    let saved = slot.base.join("logs/original.json");
    fs::rename(&plan,&saved)?;
    refused(slot.recover(&scope,Some(&sha)),"approved plan missing")?;
    held(&slot,&generated,b"test bytes",false)?;
    fs::rename(&saved,&plan)?;
    // Change the second input without changing its length. Neither row may be consumed.
    fs::write(&second,b"edit")?;
    require(awaiting(&slot,&scope)? == sha,"changed input silently replaced the proposal")?;
    refused(slot.recover(&scope,Some(&sha)),"cleanup input changed")?;
    held(&slot,&generated,b"test bytes",false)?;
    require(fs::read(&second)? == b"edit","changed cleanup input was overwritten")?;
    fs::write(&second,b"same")?;
    let extra = slot.base.join("cache/added.bin");
    fs::write(&extra,b"new")?;
    refused(slot.recover(&scope,Some(&sha)),"cleanup inventory differs from plan")?;
    held(&slot,&generated,b"test bytes",false)?;
    require(fs::read(&extra)? == b"new" && fs::read(&second)? == b"same","inventory rejection changed data")?;
    fs::rename(&extra,slot.base.join("logs/added.bin"))?;
    complete(&slot,&scope,&sha,"passed",14)
}

// Model a stop after the automatic policy published a valid proposal, before applying it.
fn saved_proposal(slot: &Slot, scope: &str) -> Result<String> {
    let terminal = slot.file("-terminal.json");
    let ticket = load(&slot.file(".ticket.json"))?;
    publish(&terminal,&json!({"slot":slot.name,"job":ticket["job"],"outcome":"interrupted",
        "exit":null,"lastConsumerExited":true,"log":null,"logSha":null}))?;
    let mut files = Vec::new();
    for name in ["build/owned/generated.bin","cache/second.bin"] {
        let file = slot.base.join(name);
        files.push(json!({"path":name,"sha256":hash(&file)?,"bytes":fs::metadata(&file)?.len()}));
    }
    let plan = slot.file(".plan.json");
    publish(&plan,&json!({"slot":slot.name,"job":ticket["job"],"phase":ticket["phase"],"scopeSha":scope,
        "terminalSha":hash(&terminal)?,"ownerRootSha256":slot.registration(&ticket)?["ownerRootSha256"],
        "outcome":"interrupted","diagnostics":format!("{}-terminal.json",slot.name),"files":files}))?;
    hash(&plan)
}

fn interrupted_plans(root: &Path, pin: &str) -> Result<()> {
    for (name,review,resume) in [("interrupted",true,false),("pending",true,true),("saved",false,true)] {
        let (slot,scope) = approval_fixture(root,pin,name,review)?;
        step(&slot,false,0,false)?;
        let generated = slot.base.join("build/owned/generated.bin");
        let second = slot.base.join("cache/second.bin");
        mkdir(&slot.base.join("cache"))?;
        fs::write(&second,b"remaining")?;
        let sha = if review { awaiting(&slot,&scope)? } else { saved_proposal(&slot,&scope)? };
        require(awaiting(&slot,&scope)? == sha,"ordinary recovery replaced an existing plan")?;
        let terminal = load(&slot.file("-terminal.json"))?;
        require(terminal["outcome"] == "interrupted" && terminal["exit"].is_null() &&
            fs::read(&second)? == b"remaining","interruption lost terminal or remaining row")?;
        held(&slot,&generated,b"test bytes",false)?;
        if !resume {
            complete(&slot,&scope,&sha,"interrupted",19)?;
            continue;
        }

        // Model only the first removal in this isolated fixture, retaining its bytes in logs.
        let pending = slot.file(".pending.json");
        publish(&pending,&json!({"planSha":sha,"freeBefore":free(&slot.base)?}))?;
        let marker = hash(&pending)?;
        let prefix = slot.base.join("logs/applied.bin");
        fs::rename(&generated,&prefix)?;
        require(awaiting(&slot,&scope)? == sha,"pending recovery changed plan")?;
        held(&slot,&second,b"remaining",true)?;
        refused(slot.recover(&scope,Some(&digest(b"other plan"))),"plan digest differs")?;
        held(&slot,&second,b"remaining",true)?;

        // Even a semantically identical plan needs the bytes recorded at the interruption.
        let plan = slot.file(".plan.json");
        let original = fs::read(&plan)?;
        let mut changed = original.clone();
        changed.push(b'\n');
        fs::write(&plan,changed)?;
        let other = hash(&plan)?;
        refused(slot.recover(&scope,Some(&sha)),"plan digest differs")?;
        refused(slot.recover(&scope,None),"interrupted teardown requires exact approved plan")?;
        refused(slot.recover(&scope,Some(&other)),"interrupted teardown requires exact approved plan")?;
        held(&slot,&second,b"remaining",true)?;
        require(hash(&pending)? == marker && !exists(&generated)?,"pending evidence changed")?;
        fs::write(&plan,original)?;
        complete(&slot,&scope,&sha,"interrupted",9)?;
        require(fs::read(&prefix)? == b"test bytes","resume disturbed archived bytes")?;
    }
    Ok(())
}

fn disjoint(a: &Slot, b: &Slot) -> Result<Value> {
    let first = request(a, "alpha-job","empty")?;
    let second = request(b,"bravo-job","cache-only")?;
    std::thread::scope(|scope| -> Result<()> {
        let pa = scope.spawn(|| a.allocate(&first,|| Ok(()),false));
        let pb = scope.spawn(|| b.allocate(&second,|| Ok(()),false));
        pa.join().map_err(|_| "first allocation panicked")??;
        pb.join().map_err(|_| "second allocation panicked")??;
        Ok(())
    })?;
    let open = a.tickets()?;
    require(open.len() == 2 && open.contains(&first) && open.contains(&second), "lost concurrent ticket")?;
    Ok(first)
}

fn late_change(root: &Path, xmake: &str, change: &str) -> Result<()> {
    let dir = root.join(change);
    fresh(&dir)?;
    let me = Slot::new(&dir,"checking",xmake)?;
    let other = Slot::new(&dir,"incoming",xmake)?;
    let mine = request(&me,"checking-job","empty")?;
    let peer = request(&other,"other-job","empty")?;
    let leaf = dir.join(".data/tmp/bf0/.data/build/nested");
    mkdir(&leaf)?;
    fs::write(dir.join("original"),"linked")?;
    if change == "released" {
        publish(&other.file(".ticket.json"), &peer)?;
        mkdir(&other.base.join("build"))?;
    }
    if change == "existing-file" { fs::write(leaf.join("plain"),"ordinary")?; }
    let outcome = me.allocate(&mine,|| {
        if change == "peer" { publish(&other.file(".ticket.json"),&peer)?; }
        match change {
            "released" => publish(&other.file(".finished.json"),&json!({"slot":"incoming","job":"other-job","status":"finished"}))?,
            "existing-file" => fs::hard_link(leaf.join("plain"),dir.join("outside"))?,
            "new-root" => mkdir(&dir.join(".data/tmp/validation-added/build"))?,
            "slot-base" => mkdir(&me.base)?,
            "slot-plan" => publish(&me.file(".plan.json"),&json!({}))?,
            _ => fs::hard_link(dir.join("original"),leaf.join("late.bin"))?,
        }
        Ok(())
    },false);
    refused(outcome,"before admission")?;
    require(!exists(&me.file(".ticket.json"))?, "stale writer left a ticket")
}

pub fn run(root: &Path, spec: &Value) -> Result<Value> {
    let dir = scratch(root,spec)?;
    let id = field(spec,"id")?;
    let pin = field(spec,"xmake_directory")?;
    let slot = |name| Slot::new(&dir,name,pin);
    let a = slot("alpha")?;
    let b = slot("bravo")?;
    let generated = a.base.join("build/owned/generated.bin");
    match id {
        "template-filenames" => {
            for (kind,expected) in [("accept",true),("reject",false)] {
                let cases = spec[kind].as_array().ok_or("missing file vectors")?;
                require(cases.len() == if expected { 9 } else { 20 }, "template coverage changed")?;
                for item in cases {
                    let name = item.as_str().ok_or("invalid template name")?.replace("{xmake}",pin);
                    require(valid_name(root,&name,pin)? == expected, &format!("unexpected template verdict {name}"))?;
                }
            }
        }
        "malformed-recovery" => {
            refused(slots::command(&dir,&json!({"action":"recover","slot":"alpha"})),"missing scopeSha")?;
            require(!exists(&a.file(".lock"))?, "malformed recovery reached lock")?;
        }
        "reserved-labels" => {
            for name in ["admission","lifecycle"] { refused(slot(name),"reserved validation")?; }
            require(!exists(&a.ledger.join("admission.lock"))?,"reserved label entered ledger")?;
        }
        "disjoint-allocations" => { disjoint(&a,&b)?; }
        "last-consumer" => {
            disjoint(&a,&b)?;
            refused(start(&slot("same")?,"alpha-job","empty"),"previous slot")?;
            step(&a,false,0,false)?;
            require(exists(&generated)? && !exists(&a.file("-terminal.json"))?,"early teardown")?;
            step(&a,true,0,false)?;
            let success = load(&a.file("-terminal.json"))?;
            require(success["outcome"] == "passed" && success["exit"] == 0 &&
                !exists(&generated)? && exists(&a.base.join("logs/retained.log"))?,"bad successful teardown")?;
            require(step(&b,true,7,false)? == 7,"lost failure code")?;
            let fail = load(&b.file("-terminal.json"))?;
            require(fail["outcome"] == "failed" && fail["exit"] == 7 && exists(&b.file(".finished.json"))? &&
                !exists(&b.base.join("build/owned/generated.bin"))?,"bad failure teardown")?;
            reviewed_consumers(&dir,pin)?;
        }
        "caller-module-path" => {
            let here = dunce::canonicalize(env::current_exe()?)?;
            let temporary = here.parent().and_then(Path::parent).ok_or("missing helper parent")?;
            require(temporary.starts_with(root.join(".data")) && temporary.ends_with("tmp"),
                "selected controller was not privately staged")?;
            ordinary(&here,true)?;
            let before = env::vars_os().collect::<std::collections::BTreeMap<_,_>>();
            let t = start(&a,"alpha-job","empty")?;
            step(&a,true,0,false)?;
            refused(a.recover(field(&t,"scopeSha")?,None),"already finished")?;
            refused(validate_arguments(&["invalid"]),"unsupported validation command")?;
            refused(validate_arguments(&["build","--project=other"]),"unsupported validation option")?;
            for relative in ["cache/cargo","cache/zig/global","cache/dotnet","tools/bin","build"] {
                let active = dir.join(".data").join(relative);
                require(driver::relocate(&dir,&a.base,&active)==a.base.join(relative),"primary backend path leaked")?;
            }
            require(driver::relocate(&dir,&a.base,&dir.join(".data-other"))==dir.join(".data-other"),
                "unrelated path changed")?;
            require(before == env::vars_os().collect(), "caller environment changed")?;
        }
        "early-setup-failure" => {
            start(&a,"early-job","empty")?;
            require(step(&a,false,7,false)? == 7, "lost setup failure")?;
            let fail = load(&a.file("-terminal.json"))?;
            require(fail["outcome"] == "failed" && fail["exit"] == 7 && !exists(&generated)? &&
                fs::read_to_string(a.ledger.join(field(&fail,"log")?))?.contains("exit 7") &&
                exists(&a.file(".finished.json"))?,"missing setup diagnostics")?;
            refused(step(&a,false,0,false),"teardown started")?;
        }
        "interrupted-recovery" => {
            let lost = request(&a,"orphan-job","missing-archive")?;
            refused(a.allocate(&lost,|| Ok(()),true),"registration interrupted")?;
            let retry = request(&b,"orphan-job","missing-archive")?;
            refused(b.allocate(&retry,|| Ok(()),false),"previous slot")?;
            a.recover(field(&lost,"scopeSha")?,None)?;
            b.allocate(&retry,|| Ok(()),false)?;
            step(&b,false,0,false)?;
            fs::write(b.file(".finished.json.interrupted.tmp"),"{")?;
            b.recover(field(&retry,"scopeSha")?,None)?;
            let result = load(&b.file("-terminal.json"))?;
            require(result["outcome"] == "interrupted" && result["exit"].is_null() && exists(&b.file(".finished.json"))?,
                "wrong interruption outcome")?;
            interrupted_plans(&dir,pin)?;
        }
        "preview-retention" => {
            for (label,value) in [("wrong-type",json!("true")),("unknown",Value::Null),("disabled",json!(false))] {
                let invalid = slot(label)?;
                let invalid_ticket = scoped_ticket(&invalid,json!({"slot":label,"job":"held","phase":"empty",
                    "mode":"apply","requirePlanApproval":value,"roots":["build/owned"],"retain":[]}))?;
                refused(invalid.allocate(&invalid_ticket,|| Ok(()),false),"invalid independent plan approval policy")?;
                require(!exists(&invalid.file(".ticket.json"))?,"malformed approval consumed a reservation")?;
            }
            let bad = ticket(&a,"wrong-job","empty","apply",&["logs"],&[])?;
            refused(a.allocate(&bad,|| Ok(()),false),"unowned cleanup")?;
            let preview = ticket(&b,"preview-job","empty","preview",&["build/owned","cache"],&[])?;
            b.allocate(&preview,|| Ok(()),false)?;
            step(&b,true,0,false)?;
            require(exists(&b.base.join("build/owned/generated.bin"))? && !exists(&b.file(".finished.json"))? &&
                exists(&b.file(".plan.json"))?,"preview changed owned data")?;
            let scope = field(&preview,"scopeSha")?;
            let sha = hash(&b.file(".plan.json"))?;
            let status = b.recover(scope,None)?;
            require(status["status"] == "preview" && status["planSha"] == sha.as_str(),"lost preview proposal")?;
            refused(b.recover(scope,Some(&sha)),"destructive teardown disabled")?;
            held(&b,&b.base.join("build/owned/generated.bin"),b"test bytes",false)?;
            changed_inputs(&dir,pin)?;
        }
        "linked-exclusions" => {
            let t = ticket(&a,"linked-job","empty","apply",&["build/owned","cache"], &["build/excluded"])?;
            a.allocate(&t,|| Ok(()),false)?;
            step(&a,false,0,false)?;
            let outside = dir.join("outside");
            fresh(&outside)?;
            fs::write(outside.join("sentinel"),"external")?;
            let excluded = a.base.join("build/excluded");
            mkdir(&excluded)?;
            let alias = excluded.join("external");
            #[cfg(windows)] create_windows_fixture_junction(&alias, &outside)?;
            #[cfg(unix)] std::os::unix::fs::symlink(&outside,&alias)?;
            for name in ["a-first","z-last"] {
                mkdir(&excluded.join(name))?;
                fs::write(excluded.join(name).join("file"),"ordinary")?;
            }
            refused(retained(&excluded),"linked or unexpected")?;
            refused(step(&a,true,0,false),"retained or unresolved")?;
            let reports = fs::read_dir(&a.ledger)?.collect::<std::result::Result<Vec<_>,_>>()?.into_iter()
                .filter(|e| e.file_name().to_string_lossy().starts_with("alpha.exceptions.")).collect::<Vec<_>>();
            require(reports.len()==1 && load(&reports[0].path())?["exceptions"] ==
                json!([{"relative":"build/excluded","kind":"retained-boundary","bytes":null}]) &&
                fs::read_to_string(outside.join("sentinel"))? == "external" && !exists(&generated)? &&
                !exists(&a.file(".finished.json"))?, "linked exclusion did not retain its exact boundary")?;
            refused(start(&b,"linked-job","empty"),"previous slot")?;
            #[cfg(unix)] {
                require(fs::read_link(&alias)? == outside,"fixture link changed")?;
                fs::remove_file(alias)?;
            }
            #[cfg(windows)] {
                ordinary(&excluded, false)?;
                windows_fixture_junction_target(&alias, &outside)?;
                fs::remove_dir(&alias)?;
                require(!exists(&alias)?, "fixture junction survived cleanup")?;
                ordinary(&outside, false)?;
                require(fs::read(outside.join("sentinel"))? == b"external", "fixture cleanup changed target")?;
                for name in ["a-first", "z-last"] {
                    require(fs::read(excluded.join(name).join("file"))? == b"ordinary",
                        "fixture cleanup changed retained sibling")?;
                }
                require(!exists(&a.file(".finished.json"))?, "fixture cleanup changed retained hold")?;
            }
        }
        "metadata-inventory" => {
            let build = dir.join(".data/tmp/bf0/.data/build");
            mkdir(&build.join("debug/deps/empty"))?;
            mkdir(&build.join("xmake"))?;
            fs::write(build.join("xmake/metadata"),"config")?;
            require(!retained(&build)?,"metadata counted as payload")?;
            mkdir(&build.join("debug/xmake"))?;
            fs::write(build.join("debug/xmake/marker"),"payload")?;
            require(retained(&build)?,"nested payload missed")?;
        }
        "capacity-budget" => {
            let roots = [".data/tmp/bf0/.data/build",".data/tmp/validation-legacy/build"];
            for path in roots {
                mkdir(&dir.join(path).join("debug"))?;
                fs::write(dir.join(path).join("debug/marker"),"retained")?;
            }
            publish(&a.ledger.join("engine-output-roots.json"), &json!({"roots":roots}))?;
            let count = || -> Result<usize> { Ok(survey(&dir,&a.ledger,&a.tickets()?,None)?.count) };
            require(count()? == 3,"lost legacy locations")?;
            let t = disjoint(&a,&b)?;
            step(&a,false,0,false)?;
            require(count()? == 5,"double counted reservation")?;
            let open = a.tickets()?;
            require(budget(&open,512)? == (2048,512),"lost reservation")?;
            capacity(3584,1024,512,&open)?;
            refused(capacity(3583,1024,512,&open),"insufficient disk")?;
            a.recover(field(&t,"scopeSha")?,None)?;
            let remaining = a.tickets()?;
            require(remaining.len()==1 && remaining[0]["slot"]=="bravo","recovery changed peer")?;
            step(&b,true,0,false)?;
            require(count()? == 3,"unexpected output count")?;
        }
        "retained-failure" => {
            start(&a,"failed-job","empty")?;
            require(step(&a,false,7,true)? == 7 && load(&a.file("-terminal.json"))?["exit"]==7 &&
                !exists(&a.file(".finished.json"))?, "failed reservation was released")?;
            start(&b,"other-job","empty")?;
            step(&b,true,0,false)?;
            let remaining = a.tickets()?;
            require(remaining.len()==1 && remaining[0]["slot"]=="alpha" &&
                fs::read_to_string(a.base.join("build/unowned.bin"))? == "unchanged", "unrelated work changed failure evidence")?;
        }
        "concurrent-duplicate" => {
            let mine = request(&a,"same-job","empty")?;
            let peer = request(&b,"same-job","empty")?;
            refused(a.allocate(&mine,|| {
                let _guard = lock(&a.ledger.join("admission.lock"),false)?;
                publish(&b.file(".ticket.json"),&peer)
            },false),"previous slot")?;
            require(!exists(&a.file(".ticket.json"))?, "losing writer published")?;
        }
        "hardlink-order" => {
            for prefix in ["a","z"] {
                let base = dir.join(prefix);
                mkdir(&base.join("middle"))?;
                fs::write(base.join("middle/file"),"child")?;
                fs::write(base.join("middle.bin"),"ordinary")?;
                let source = dir.join(format!("original-{prefix}"));
                fs::write(&source,"linked")?;
                fs::hard_link(source,base.join(format!("{prefix}.bin")))?;
                refused(retained(&base),"linked or unexpected")?;
            }
        }
        "admission-recheck" => {
            for change in ["no-peer","peer","released","existing-file","new-root","slot-base","slot-plan"] {
                late_change(&dir,pin,change)?;
            }
            let ticket = start(&a,"cancelled-job","empty")?;
            refused(a.selected_with("cancelled-job","setup",&digest(b"other scope"),false,|| Ok(()),|_| Ok(0)),
                "wrong active job or scope")?;
            refused(a.selected_with("cancelled-job","setup",field(&ticket,"scopeSha")?,false,|| {
                fs::write(a.base.join("CANCEL"),b"cancel")?;
                Ok(())
            },|_| Ok(0)),"cancelled validation slot")?;
            refused(step(&a,true,0,false),"cancelled validation slot")?;
            require(!exists(&a.file(".running.json"))? && !exists(&a.file("-terminal.json"))? &&
                !exists(&generated)? && a.tickets()? == [ticket],"cancelled step changed reservation")?;
            private_admission(&dir,pin)?;
        }
        _ => return Err("unknown lifecycle test".into())
    }
    Ok(json!({"id":id,"result":"pass","evidence":dir}))
}

// All identities and inert files below live in the case's fresh scratch.
// No selected process, production scope or executable is requested here.
fn private_admission(dir: &Path, xmake: &str) -> Result<()> {
    use private_image::{preflight,check,Completion};
    let root = dir.join("packaging");
    fresh(&root)?;
    let absent = Slot::new(&root,"unreviewed",xmake)?;
    start(&absent,"other","empty")?;
    for command in ["build","test"] {
        refused(absent.selected("other",command,false,|_| Err("unexpected consumer start".into())),
            "missing reviewed privateHelper")?;
    }
    preflight(&absent,"other",validate_arguments(&["--label","test","check"])?)?;
    refused(slots::selected_command(&json!({"argv":["--label","check","build"],"offline":false})),
        "requires offline mode")?;
    require(!exists(&absent.file(".running.json"))? && !exists(&absent.file("-terminal.json"))?,
        "missing helper approval consumed a reservation")?;

    let target = "x86_64-pc-windows-gnullvm";
    let role = "workspace/build->workspace/test";
    let file = "wreckshop-private-files.exe";
    let mut lines = vec![];
    for name in [".cargo/config.toml","game/shared/networking/connection/private_process.rs",
        "game/shared/networking/connection/private_windows.rs","game/shared/networking/connection/private_unix.rs",
        "tools/pipeline/domains/daybreak/native/Cargo.toml","tools/pipeline/domains/daybreak/native/Cargo.lock",
        "tools/pipeline/domains/daybreak/native/src/main.rs","tools/pipeline/domains/build/private_files.lua",
        "tools/pipeline/domains/build/cargo.lua","tools/pipeline/backends/windows/build.lua"] {
        let path = root.join(name);
        mkdir(path.parent().ok_or("missing fixture directory")?)?;
        fs::write(path,b"input")?;
        lines.push(format!("{}  {name}",digest(b"input")));
    }
    lines.sort();
    publish(&root.join("tools/pipeline/backends/windows/rust.json"),&json!({"Target":target,"Version":"1.2.3"}))?;
    let image = json!({"file":file,"target":target,"sha256":digest(b"dummy"),"inputsSha256":digest(lines.join("\n").as_bytes()),
        "manifestSha256":digest(b"input"),"lockSha256":digest(b"input"),"compilerSha256":digest(b"compiler"),
        "linkerSha256":digest(b"linker")});
    let fixture = |name: &str, phase: &str, retain: &[&str]| -> Result<(Slot,Value)> {
        let slot = Slot::new(&root,name,xmake)?;
        let mut ticket = json!({"slot":name,"job":"fixture","phase":phase,"peak":1024,"floor":0});
        let mut helper = json!({"schema":1,"role":role,"slot":name,"job":"fixture","phase":phase,
            "ownerRootSha256":slot.registration(&ticket)?["ownerRootSha256"],"image":image});
        match name {
            "foreign" => helper["job"] = json!("other"),
            "stale" => helper["image"]["inputsSha256"] = json!(digest(b"old")),
            "wide" => helper["role"] = json!("workspace/*"),
            _ => ()
        }
        let path = slot.file(".scope.json");
        publish(&path,&json!({"slot":name,"job":"fixture","phase":phase,"mode":"apply","roots":["build"],
            "retain":retain,"privateHelper":helper}))?;
        ticket["scopeSha"] = json!(hash(&path)?);
        Ok((slot,ticket))
    };
    for (name,phase,keep,reason) in [
        ("negative","missing-archive",&[][..],"unavailable for this phase"),
        ("foreign","empty",&[][..],"owner, role or phase"),
        ("wide","empty",&[][..],"owner, role or phase"),
        ("reserved","empty",&["build/pipeline/PRIVATE-FILES/windows/held"][..],"retained private helper"),
        ("pinned","empty",&["build/debug/deps"][..],"retained private helper")
    ] {
        let (slot,ticket) = fixture(name,phase,keep)?;
        refused(slot.allocate(&ticket,||Ok(()),false),reason)?;
        require(!exists(&slot.file(".ticket.json"))? && !exists(&slot.base)?, "bad helper approval allocated a slot")?;
    }
    let (slot,ticket) = fixture("approved","cache-only",&[])?;
    if !cfg!(all(windows,target_arch="x86_64")) {
        return refused(slot.allocate(&ticket,||Ok(()),false),"invalid private helper platform");
    }
    let (stale,bad) = fixture("stale","empty",&[])?;
    refused(stale.allocate(&bad,||Ok(()),false),"inputs changed")?;
    slot.allocate(&ticket,||Ok(()),false)?;
    let scope = inventory::Scope::read(&slot.ledger,&ticket)?;
    let rust = slot.base.join(format!("tools/rust/1.2.3-{target}"));
    let lld = rust.join("lib/rustlib").join(target).join("bin");
    mkdir(&lld)?;
    mkdir(&rust.join("bin"))?;
    fs::write(rust.join("bin/rustc.exe"),b"compiler")?;
    fs::write(lld.join("rust-lld.exe"),b"different")?;
    refused(preflight(&slot,"fixture","build"),"compiler or linker changed")?;
    fs::write(lld.join("rust-lld.exe"),b"linker")?;
    preflight(&slot,"fixture","build")?;
    refused(preflight(&slot,"fixture","test"),"unexpected selected helper outputs")?;
    let published = slot.base.join("build/debug").join(file);
    let sibling = slot.base.join("build/debug/deps").join(file);
    let proof = slot.base.join("build/private-files.json");
    mkdir(&slot.base.join("build/debug/deps"))?;
    fs::write(&published,b"dummy")?;
    refused(preflight(&slot,"fixture","build"),"unsealed selected")?;
    mkdir(&slot.base.join("build/pipeline/private-files/windows/x86_64"))?;

    for (run,test) in [("2026-12-01_10-10-10","2026-12-01_10-10-11"),("2026-12-01_10-10-10_02","2026-12-01_10-10-11_02")] {
        let log = format!("approved-step-{}.log",nonce());
        let path = slot.ledger.join(&log);
        fs::write(&path,b"build")?;
        let [request,started,finished] = driver::names(&path);
        publish(&request,&json!({"log":log,"action":"consume","slot":slot.name,"job":"fixture","task":"ws-slot",
            "argv":["--label=test","build"],"scopeSha":ticket["scopeSha"],"offline":true,"data":slot.base}))?;
        let step = hash(&request)?;
        publish(&started,&json!({"step":step}))?;
        let source = json!({"schema":1,"role":role,"slot":slot.name,"job":"fixture","phase":"cache-only",
            "ownerRootSha256":slot.registration(&ticket)?["ownerRootSha256"],"scopeSha":ticket["scopeSha"],
            "run":run,"log":log,"step":step,"privateHelper":image});
        let row = |action: &str, id: &str| -> Result<PathBuf> {
            let dir = slot.base.join("validation/workspace").join(action).join(id);
            mkdir(&dir)?;
            let path = dir.join("result.json");
            publish(&path,&json!({"schema":1,"subject":format!("workspace/{action}"),"run":id,
                "validationSlot":slot.name,"validationJob":"fixture","offline":true,"result":"pass","exitCode":0,
                "platform":target,"arch":"x86_64","build":{"target":target,"role":action,
                    "privateHelper":image,"privateSource":source}}))?;
            Ok(path)
        };
        let original = serde_json::to_vec_pretty(&source)?;
        fs::write(&proof,&original)?;
        let receipt = row("build",run)?;
        refused(preflight(&slot,"fixture","test"),"build seals")?;
        refused(preflight(&slot,"fixture","build"),"build seals")?;
        let spec = json!({"run":run});
        let complete = Completion { log:&log,step:&step,spec:&spec };
        let seal = check(&slot,&ticket,&scope,"build",Some(complete))?.ok_or("missing build seal")?;
        require(seal == json!({"step":step,"privateSourceSha256":hash(&proof)?,"privateReceiptSha256":hash(&receipt)?})
            && load(&started)? == json!({"step":step}),"changed step marker or incomplete seals")?;
        publish(&finished,&seal)?;
        fs::write(&proof,serde_json::to_vec(&source)?)?;
        refused(preflight(&slot,"fixture","test"),"build seals")?;
        fs::write(&proof,&original)?;
        let bytes = fs::read(&receipt)?;
        fs::write(&receipt,serde_json::to_vec(&load(&receipt)?)?)?;
        refused(preflight(&slot,"fixture","build"),"build seals")?;
        fs::write(&receipt,bytes)?;
        preflight(&slot,"fixture","test")?;
        if !exists(&sibling)? {
            refused(private_image::staged(&slot,&ticket,&scope),"unexpected selected helper outputs")?;
            fs::copy(&published,&sibling)?;
        }
        require(private_image::staged(&slot,&ticket,&scope)? == seal,"wrong pre-execution build seal")?;
        row("test",test)?;
        let spec = json!({"run":test});
        let complete = Completion { log:"test",step:"different",spec:&spec };
        require(check(&slot,&ticket,&scope,"test",Some(complete))?.is_none(),"test issued a build seal")?;
        preflight(&slot,"fixture","build")?;
    }
    fs::write(&sibling,b"wrong")?;
    refused(preflight(&slot,"fixture","test"),"wrong selected private helper bytes")?;
    fs::write(&sibling,b"dummy")?;
    mkdir(&slot.base.join("testing/workspace/build/2026-12-01_10-10-10_02-other"))?;
    refused(preflight(&slot,"fixture","test"),"ambiguous newest")?;
    mkdir(&slot.base.join("logs/workspace/build/2026-12-01_10-10-12"))?;
    refused(private_image::staged(&slot,&ticket,&scope),"not the latest")?;
    for command in ["build","test"] {
        refused(slot.selected("fixture",command,false,|_| Err("unexpected consumer start".into())),
            "not the latest")?;
    }
    fs::hard_link(&published,root.join("linked-image"))?;
    refused(preflight(&slot,"fixture","build"),"linked or unexpected")?;
    require(!exists(&slot.file(".running.json"))? && !exists(&slot.file("-terminal.json"))?,
        "failed private preflight consumed the slot")
}
