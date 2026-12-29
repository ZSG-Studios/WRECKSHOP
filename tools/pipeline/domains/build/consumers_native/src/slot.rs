//! An explicit selected run must remain registered throughout the operation.
//! The ledger is read-only. All writes go beneath its one active data root.
use super::*;

const SLOT:&str="WRECKSHOP_VALIDATION_SLOT";
const JOB:&str="WRECKSHOP_VALIDATION_JOB";
const DATA:&str="WRECKSHOP_VALIDATION_DATA";
const STEP:&str="WRECKSHOP_VALIDATION_STEP";

pub fn primary()->bool{[SLOT,JOB,DATA,STEP].iter().all(|s|env::var_os(s).is_none())}

fn absent(path:&Path)->bool{
    fs::symlink_metadata(path).is_err_and(|e|e.kind()==std::io::ErrorKind::NotFound)
}
fn load(path:&Path)->Result<(V,String)>{
    use std::io::Read;
    let mut bytes=Vec::new();
    private_file(path)?.read_to_end(&mut bytes)?;
    Ok((serde_json::from_slice(&bytes)?,sha(bytes)))
}
pub fn data(root:&Path,request:&V,work:&Path)->Result<PathBuf>{
    let owner=root.join(".data");
    if primary() {
        require!(["slot","job","data_root","phase","step","registration"].iter().all(|k|request.get(*k).is_none()),
            "selected request without an active environment");
        if let Ok(relative)=work.strip_prefix(owner.join("tmp")) {
            require!(!relative.starts_with("validation-lifecycle")&&
                !relative.iter().next().is_some_and(|s|s.to_string_lossy().starts_with("validation-")),
                "selected work supplied to a primary operation");
        }
        return Ok(owner)
    }
    require!(request["suite"]=="history" && matches!(request["id"].as_str(),Some("claim"|"receipt"|"retain")),
        "only production history writes may use a selected validation slot");
    let name=string(&request["slot"])?;
    let job=string(&request["job"])?;
    let phase=string(&request["phase"])?;
    require!(Regex::new(r"^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$")?.is_match(name)&&name.len()<=24&&
        !matches!(name,"admission"|"lifecycle")&&Regex::new(r"^[a-z][a-z0-9-]{0,23}$")?.is_match(job)
        && matches!(phase,"empty"|"cache-only"|"missing-archive"),"invalid slot identity");
    let tmp=owner.join("tmp");
    let base=tmp.join(format!("validation-{name}"));
    let ledger=tmp.join("validation-lifecycle");
    require!(env::var(SLOT)?==name&&env::var(JOB)?==job&&Path::new(&env::var(DATA)?)==base&&
        Path::new(string(&request["data_root"])?)==base,"selected data or job mismatch");
    require!(env::var_os("WRECKSHOP_FIXTURE_TASK").is_none()&&env::var_os("WRECKSHOP_FIXTURE_RUN").is_none(),
        "unexpected fixture context");
    require!(work.parent()==Some(base.join("tmp").as_path())&&
        work.file_name().and_then(|s|s.to_str()).is_some_and(|s|s.starts_with("build-evidence-")),
        "evidence request outside selected temporary directory");
    ordinary(&base)?;
    ordinary(&ledger)?;
    let file=|suffix:&str|ledger.join(format!("{name}{suffix}"));
    for suffix in ["-terminal.json",".plan.json",".pending.json",".finished.json"]{
        require!(absent(&file(suffix)),"validation step has ended");
    }
    require!(absent(&base.join("CANCEL")),"cancelled validation step");
    let (ticket,ticket_hash)=load(&file(".ticket.json"))?;
    let (running,running_hash)=load(&file(".running.json"))?;
    let (scope,scope_hash)=load(&file(".scope.json"))?;
    let marker=base.join(".validation-slot.json");
    require!(private_file(&marker)?.metadata()?.len()<=4096,"oversized slot marker");
    let (registration,marker_hash)=load(&marker)?;
    require!(request["registration"]==json!({"ticket":ticket_hash,"running":running_hash,"scope":scope_hash,"marker":marker_hash}),
        "validation registration changed");
    require!([&ticket,&running,&scope].iter().all(|v|v["slot"]==name&&v["job"]==job)
        && ticket["phase"]==phase&&scope["phase"]==phase&&ticket["scopeSha"]==scope_hash
        && matches!(scope["mode"].as_str(),Some("preview"|"apply"))
        && !array(&scope["roots"])?.is_empty()&&scope["retain"].is_array(),"validation scope differs");
    let owner=root.to_str().ok_or("invalid owner root")?;
    let owner=if cfg!(windows){owner.replace('/',"\\").to_uppercase()}else{owner.to_owned()};
    require!(registration==json!({"schema":1,"slot":name,"phase":phase,"ownerRootSha256":sha(owner)}),
        "unregistered validation owner");
    let log=string(&running["log"])?;
    require!(Regex::new(&format!(r"^{name}-step-[a-f0-9]{{32}}\.log$"))?.is_match(log),"wrong validation log");
    private_file(&ledger.join(log))?;
    let step=env::var(STEP)?;
    let (selected,hash)=load(&ledger.join(format!("{log}.request.json")))?;
    let (started,_)=load(&ledger.join(format!("{log}.started.json")))?;
    require!(request["step"]==step&&hash==step&&started==json!({"step":step})&&
        selected["slot"]==name&&selected["job"]==job&&selected["log"]==log&&selected["scopeSha"]==scope_hash&&
        selected["git"]==request["git"]&&selected["gitSha"]==request["gitSha"]&&
        selected["action"]=="consume"&&selected["task"]=="ws-slot"&&selected["offline"]==true&&
        Path::new(string(&selected["data"])?)==base&&absent(&ledger.join(format!("{log}.finished.json"))),
        "step not bound to an active selected consumer");
    let lock=file(".lock");
    private_file(&lock)?;
    let owner=fs::OpenOptions::new().read(true).write(true).open(lock)?;
    require!(matches!(owner.try_lock(),Err(fs::TryLockError::WouldBlock)),"validation owner not active");
    if request["id"]=="receipt"{
        let record=&request["spec"];
        require!(record["validationSlot"]==name&&record["validationJob"]==job,"receipt owner differs");
    }
    Ok(base)
}
pub fn active(ctx:&Context)->Result<()>{
    require!(data(&ctx.root,&ctx.request,&ctx.work)?==ctx.data,"validation owner changed");
    Ok(())
}

const TARGET:&str="x86_64-pc-windows-gnullvm";
const ROLE:&str="workspace/build->workspace/test";

fn reader(ctx:&Context)->Result<()> {
    let request=&ctx.request;
    require!(cfg!(all(windows,target_arch="x86_64"))&&!primary()&&request["suite"]=="history"&&request["id"]=="receipt"
        &&request["host"]=="windows"&&request["target"]==TARGET&&request["suffix"]==".exe",
        "selected workspace receipt requires its native Windows reader");
    let (pins,_)=load(&ctx.root.join("tools/pipeline/backends/windows/rust.json"))?;
    let version=string(&pins["Version"])?;
    require!(pins["Target"]==TARGET&&Regex::new(r"^[0-9]+\.[0-9]+\.[0-9]+$")?.is_match(version),
        "unexpected selected Rust toolchain");
    let rust=ctx.data.join("tools/rust").join(format!("{version}-{TARGET}"));
    let output=ctx.data.join("build");
    require!(Path::new(string(&request["output"])?)==output&&Path::new(string(&request["rust"])?)==rust&&
        Path::new(string(&request["rustc"])?)==rust.join("bin/rustc.exe")&&
        Path::new(string(&request["linker"])?)==rust.join("lib/rustlib").join(TARGET).join("bin/rust-lld.exe"),
        "selected workspace tools do not belong to this slot");
    // The evidence reader itself is a Cargo product and may have a deps hard link.
    let expected=output.join("verification/evidence").join(TARGET).join("debug/wreckshop-build-evidence.exe");
    ordinary(&expected)?;
    require!(env::current_exe()?.canonicalize()?==expected.canonicalize()?&&
        string(&request["helper_sha256"])?.eq_ignore_ascii_case(&digest(&expected)?),
        "wrong selected receipt reader");
    Ok(())
}

fn workspace_args(args:&V,action:&str)->Result<()>{
    require!(array(args)?.last().is_some_and(|v|v==action),"wrong selected workspace command");
    let mut values=array(args)?.iter().map(string);
    let mut options=BTreeSet::new();
    let mut selected=false;
    while let Some(arg)=values.next() {
        let arg=arg?;
        if arg==action&&!selected {selected=true;continue}
        let (key,value)=arg.split_once('=').map_or((arg,None),|(k,v)|(k,Some(v)));
        require!(options.insert(key),"repeated workspace option");
        match key {
            "--offline"=>require!(value.is_none(),"invalid offline switch"),
            "--label"|"--keep"=>{
                let v=if let Some(v)=value{v}else{values.next().ok_or("missing workspace option")??};
                require!(!v.is_empty()&&!v.starts_with('-')&&(key!="--keep"||v.bytes().all(|b|b.is_ascii_digit())&&v.parse::<i32>()?>0),
                    "invalid workspace option");
            },
            _=>return Err("unexpected workspace argument".into())
        }
    }
    require!(selected,"missing selected workspace command");
    Ok(())
}

fn command(ctx:&Context,ledger:&Path,log:&str,step:&str,action:&str)->Result<()>{
    let name=string(&ctx.request["slot"])?;
    require!(Regex::new(&format!(r"^{name}-step-[a-f0-9]{{32}}\.log$"))?.is_match(log),"wrong workspace log");
    private_file(&ledger.join(log))?;
    let (record,hash)=load(&ledger.join(format!("{log}.request.json")))?;
    let (started,_)=load(&ledger.join(format!("{log}.started.json")))?;
    workspace_args(&record["argv"],action)?;
    require!(hash==step&&started==json!({"step":step})&&record["slot"]==name&&record["job"]==ctx.request["job"]
        &&record["scopeSha"]==ctx.request["registration"]["scope"]
        &&record["log"]==log&&record["task"]=="ws-slot"&&record["action"]=="consume"&&record["offline"]==true
        &&Path::new(string(&record["data"])?)==ctx.data,
        "unbound workspace {action} step");
    Ok(())
}

fn owned_outputs(scope:&V)->Result<()> {
    let paths=|key:&str|->Result<Vec<String>> {
        let mut paths=Vec::new();
        for v in array(&scope[key])? {
            let path=string(v)?;
            safe(path)?;
            paths.push(path.to_ascii_lowercase());
        }
        Ok(paths)
    };
    let roots=paths("roots")?;
    let retain=paths("retain")?;
    let under=|name:&str,base:&str|name==base||name.strip_prefix(base).is_some_and(|tail|tail.starts_with('/'));
    let tree="build/pipeline/private-files";
    for name in [tree,"build/private-files.json","build/debug/wreckshop-private-files.exe",
        "build/debug/deps/wreckshop-private-files.exe"] {
        require!(roots.iter().any(|r|under(name,r))&&!roots.iter().any(|r|r==name)&&
            !retain.iter().any(|r|under(name,r)),"workspace helper output outside the scoped roots");
    }
    require!(!roots.iter().chain(&retain).any(|p|under(p,tree)),"overlapping or retained helper project");
    Ok(())
}

fn approved_image<'a>(scope:&'a V,marker:&V)->Result<&'a V> {
    require!(matches!(scope["phase"].as_str(),Some("empty"|"cache-only")),"unsupported workspace helper phase");
    owned_outputs(scope)?;
    let grant=&scope["privateHelper"];
    let image=&grant["image"];
    require!(grant==&json!({"schema":1,"role":ROLE,"slot":scope["slot"],"job":scope["job"],
        "phase":scope["phase"],"ownerRootSha256":marker["ownerRootSha256"],"image":image}),
        "no matching scoped workspace helper");
    require!(image.as_object().is_some_and(|fields|fields.len()==8)&&image["file"]=="wreckshop-private-files.exe"
        &&image["target"]==TARGET,"wrong selected private helper");
    for name in ["sha256","inputsSha256","manifestSha256","lockSha256","compilerSha256","linkerSha256"]{
        let hash=string(&image[name])?;
        require!(hash.len()==64&&hash.bytes().all(|b|b.is_ascii_hexdigit()&&!b.is_ascii_lowercase()),
            "invalid selected helper pin {name}");
    }
    Ok(image)
}

fn seal_matches(seal:&V,step:&str,source:&str,receipt:&str)->Result<()>{
    require!(seal==&json!({"step":step,"privateSourceSha256":source,"privateReceiptSha256":receipt}),
        "selected build completion does not seal both files");
    Ok(())
}

// Pure contract checks use synthetic records. They never acquire or register a slot.
pub fn receipt_controls(fixture:&V)->Result<()> {
    let owner=sha("fixture owner");
    let marker=json!({"ownerRootSha256":owner});
    let mut image=fixture.clone();
    image["target"]=json!(TARGET);
    let mut scope=json!({"slot":"fixture","job":"check","phase":"empty","roots":["build"],"retain":[]});
    scope["privateHelper"]=json!({"schema":1,"role":ROLE,"slot":"fixture","job":"check","phase":"empty",
        "ownerRootSha256":owner,"image":image});
    approved_image(&scope,&marker)?;
    let mut held=scope.clone();
    held["retain"]=json!(["build/pipeline/private-files/cache"]);
    require!(approved_image(&held,&marker).is_err(),"retained helper subtree accepted");
    held["retain"]=json!(["build/debug"]);
    require!(approved_image(&held,&marker).is_err(),"retained helper image accepted");
    held["retain"]=json!([]);
    held["phase"]=json!("missing-archive");
    held["privateHelper"]["phase"]=held["phase"].clone();
    require!(approved_image(&held,&marker).is_err(),"unavailable helper phase accepted");
    for field in ["role","slot","job","phase","ownerRootSha256","image"] {
        let mut wrong=scope.clone();
        wrong["privateHelper"][field]=V::Null;
        require!(approved_image(&wrong,&marker).is_err(),"incomplete helper grant accepted {field}");
    }
    workspace_args(&json!(["--offline","--keep=1","build"]),"build")?;
    for args in [json!(["catalog","build"]),json!(["--label","build"]),json!(["test"]),json!(["build","--rebuild"])]{
        require!(workspace_args(&args,"build").is_err(),"unrelated step accepted as a build");
    }
    let seal=json!({"step":"step","privateSourceSha256":"source","privateReceiptSha256":"receipt"});
    seal_matches(&seal,"step","source","receipt")?;
    for field in ["step","privateSourceSha256","privateReceiptSha256"] {
        let mut wrong=seal.clone();
        wrong[field]=json!("changed");
        require!(seal_matches(&wrong,"step","source","receipt").is_err(),"changed completion accepted {field}");
    }
    Ok(())
}

pub fn workspace_receipt(ctx:&Context,row:&V)->Result<()> {
    active(ctx)?;
    reader(ctx)?;
    let name=string(&ctx.request["slot"])?;
    let ledger=ctx.root.join(".data/tmp/validation-lifecycle");
    let record=|key:&str|load(&ledger.join(format!("{name}.{key}.json")));
    let (scope,scope_sha)=record("scope")?;
    let (running,running_sha)=record("running")?;
    let (marker,marker_sha)=load(&ctx.data.join(".validation-slot.json"))?;
    let pins=&ctx.request["registration"];
    require!(pins["scope"]==scope_sha&&pins["running"]==running_sha&&pins["marker"]==marker_sha,
        "workspace registration changed");
    let image=approved_image(&scope,&marker)?;
    let source_path=ctx.data.join("build/private-files.json");
    let (source,source_sha)=load(&source_path)?;
    let run=string(&source["run"])?;
    history::stamp(run)?;
    let log=string(&source["log"])?;
    let step=string(&source["step"])?;
    require!(source==json!({"schema":1,"role":ROLE,"slot":name,"job":ctx.request["job"],"phase":ctx.request["phase"],
        "ownerRootSha256":marker["ownerRootSha256"],"scopeSha":scope_sha,"run":run,"log":log,"step":step,"privateHelper":image})
        &&row["build"]["privateSource"]==source&&row["build"]["privateHelper"]==*image,"unapproved private helper provenance");
    command(ctx,&ledger,log,step,"build")?;
    let current=string(&running["log"])?;
    let active_step=string(&ctx.request["step"])?;
    receipts::selected_workspace(ctx,row)?;
    match string(&row["subject"])? {
        "workspace/build"=>require!(current==log&&step==active_step&&row["run"]==run,"private source is from another build"),
        "workspace/test"=>{
            require!(current!=log&&step!=active_step&&row["run"]!=run,"test cannot serve as its own build");
            command(ctx,&ledger,current,active_step,"test")?;
            let finished=ledger.join(format!("{log}.finished.json"));
            let (seal,seal_sha)=load(&finished)?;
            let receipt=string(&seal["privateReceiptSha256"])?;
            seal_matches(&seal,step,&source_sha,receipt)?;
            let build=receipts::selected_build(ctx,run,receipt,row)?;
            command(ctx,&ledger,log,step,"build")?;
            require!(build["build"]["privateSource"]==source&&build["build"]["privateHelper"]==*image&&
                history::timestamp(&build["finishedAt"])?<=history::timestamp(&row["startedAt"])?&&
                load(&finished)?.1==seal_sha,"changed or unrelated selected build");
        },
        _=>return Err("wrong selected workspace subject".into())
    }
    require!(load(&source_path)?.1==source_sha,"private helper source changed during receipt verification");
    reader(ctx)?;
    active(ctx)
}
