use super::*;
use history::{claim,retain,TREES};
const TEST:&str="workspace/test";
const GUEST:&str="addons/rust/movement";
const BUILD:&str="workspace/build";
const DISCOVERY:&str="workspace/discovery";
const UNKNOWN:&str="addons/rust/probe";
fn fixture(data:&Path,s:&str,n:&str,index:usize,list:bool)->Result<()> {
    for tree in TREES {
        let dir=data.join(tree).join(s).join(n);
        directory(&dir)?;
        fs::write(dir.join("fixture"),"evidence")?;
    }
    let path=data.join("validation").join(s).join(n).join("result.json");
    if index==8 {fs::write(path,"{")?;return Ok(())}
    let status=if index==7 {"interrupted"} else {["pass","fail","blocked","listed"][index%4]};
    publish(&path,&json!({"subject":s,"run":n,"listOnly":list,"result":status,
        "finishedAt":format!("2025-12-27T12:{index:02}:15Z")}))
}
fn mirrors(data:&Path,s:&str,names:&[String],present:bool)->Result<()> {
    for name in names {
        for tree in TREES {
            let p=data.join(tree).join(s).join(name);
            require!(p.try_exists()?==present,"unexpected mirror {}",p.display());
            if present {require!(fs::read(p.join("fixture"))?==b"evidence","fixture changed")}
        }
    }
    Ok(())
}
pub fn worker(data:&Path,name:&str,limit:u64)->Result<()> {
    require!(matches!(name,"first"|"second"|"timeout") && data.ends_with("history"),"invalid claim worker");
    ordinary(data)?;
    fs::File::create_new(data.join(format!("{name}.ready")))?;
    let start=Instant::now();
    while !data.join("go").try_exists()? {
        require!(start.elapsed()<Duration::from_millis(limit),"start signal timed out");
        thread::sleep(Duration::from_millis(10));
    }
    let mut f=fs::File::create_new(data.join(format!("{name}.txt")))?;
    for _ in 0..100 {writeln!(f,"{}",claim(data,&[TEST],"2025-12-27_13-00-00","history-check")?)?}
    Ok(())
}
fn concurrent(data:&Path)->Result<V> {
    let mut children=Vec::new();
    let outcome=(||->Result<V>{
        for name in ["first","second"] {
            children.push(Command::new(env::current_exe()?).arg("claim-worker").arg(data).arg(name).spawn()?);
        }
        let start=Instant::now();
        while !data.join("first.ready").exists() || !data.join("second.ready").exists() {
            require!(start.elapsed()<Duration::from_secs(60),"worker not ready");
            for c in &mut children {require!(c.try_wait()?.is_none(),"worker exited prematurely")}
            thread::sleep(Duration::from_millis(10));
        }
        fs::File::create_new(data.join("go"))?;
        for c in &mut children {
            while c.try_wait()?.is_none() {
                require!(start.elapsed()<Duration::from_secs(120),"claim worker timeout");
                thread::sleep(Duration::from_millis(10));
            }
            require!(c.wait()?.success(),"claim worker failed");
        }
        let mut names=BTreeSet::new();
        for file in ["first.txt","second.txt"] {
            let text=fs::read_to_string(data.join(file))?;
            require!(text.lines().count()==100,"wrong claim count");
            for n in text.lines(){require!(names.insert(n.to_owned()),"duplicate claim {n}")}
        }
        Ok(json!({"unique":names.len()}))
    })();
    for mut c in children {let _=c.kill();let _=c.wait();}
    outcome
}
fn upstream_check_subject(inventory:&V,work:&Path,selector:&str,operation:&str,scope:&[&str],features:&str)->Result<V>{
    let root=work.join("checkout");
    let data=root.join(".data");
    let subject=format!("workspace/upstream-check/{selector}");
    require!(history::allowed(inventory,&subject),"unknown upstream history subject: {subject}");
    let run=claim(&data,&[&subject],"2025-12-27_12-00-00","")?;
    let target="x86_64-pc-windows-gnullvm";
    let backend="tools/pipeline/backends/windows";
    let input_paths=["Cargo.toml","Cargo.lock",".cargo","engine","game","addons","experiences",
        "tools/addons/dotnet/pack","tools/pipeline/core","tools/pipeline/domains/build",
        "tools/pipeline/domains/daybreak/native",backend,"tools/tests/expected.json","xmake.lua",
        "tools/windows/zig.rs"];
    let mut inputs=BTreeMap::new();
    for name in input_paths {
        let file=if name=="Cargo.toml"||name=="Cargo.lock"||name=="xmake.lua"||name.ends_with(".json")||name.ends_with(".rs"){
            name.to_owned()
        }else{format!("{name}/fixture")};
        let path=root.join(&file);
        directory(path.parent().ok_or("missing fixture parent")?)?;
        fs::write(&path,file.as_bytes())?;
        inputs.insert(file,digest(&path)?);
    }
    let rust_pin=format!("{backend}/rust.json");
    let package_pin=format!("{backend}/packages.json");
    let rust_record=json!({"Version":"1.101.0","Target":target}).to_string();
    for (file,bytes) in [(rust_pin.as_str(),rust_record.as_str()),
        (package_pin.as_str(),"[]")] {
        let path=root.join(file);
        fs::write(&path,bytes)?;
        inputs.insert(file.to_owned(),digest(&path)?);
    }
    let logs=data.join("logs").join(&subject).join(&run);
    directory(&logs)?;
    let stdout=logs.join("cargo.stdout");
    let stderr=logs.join("cargo.stderr");
    let stdout_bytes=b"fixture Cargo stdout\n";
    let stderr_bytes=b"";
    fs::write(&stdout,stdout_bytes)?;
    fs::write(&stderr,stderr_bytes)?;
    let output=data.join("build");
    let target_dir=output.join("upstream-check").join(selector);
    directory(&target_dir)?;
    let rust=data.join("tools/rust").join(format!("1.101.0-{target}"));
    let cargo=rust.join("bin/cargo.exe");
    directory(cargo.parent().ok_or("missing Cargo fixture parent")?)?;
    let cargo_bytes=b"fixture Cargo executable";
    fs::write(&cargo,cargo_bytes)?;
    let output_lock=data.join("locks/native-products.lock");
    let mut cargo_command=json!(["cargo",operation,"--locked","--offline","--target",target,"--target-dir",target_dir]);
    let args=cargo_command.as_array_mut().ok_or("missing fixture Cargo arguments")?;
    args.extend(scope.iter().map(|arg|json!(arg)));
    if selector!="workspace" {
        args.extend([json!("--features"),json!(features)]);
    }

    let mut row=json!({
        "schema":1,"run":run,"subject":subject,"offline":true,"platform":target,"arch":"x86_64",
        "startedAt":"2025-12-27T12:00:00Z","finishedAt":"2025-12-27T12:00:01Z",
        "stage":"upstream-check","exitCode":0,"cargoExitCode":0,"result":"pass",
        "source":{"commit":"0123456789abcdef0123456789abcdef01234567","diffSha256":sha(b""),
            "rustPinSha256":inputs[&rust_pin],"toolPinsSha256":inputs[&package_pin]},
        "cargoLockSha256":inputs["Cargo.lock"],"workspaceManifestSha256":inputs["Cargo.toml"],
        "inputPaths":input_paths,"inputs":inputs,
        "command":["xmake","ws","--offline","upstream-check",selector],
        "cargoCommand":cargo_command,
        "cargoProgram":cargo,"cargoProgramSha256":sha(cargo_bytes),
        "targetDirectory":target_dir,"outputLock":output_lock,
        "build":{"target":target,"role":"upstream-check","features":features,"compiler":"rustc fixture","linker":"LLD fixture"},
        "required":["compiler","linker"],
        "logFiles":{"stdout":stdout,"stderr":stderr},"logs":{"stdout":sha(stdout_bytes),"stderr":sha(stderr_bytes)}
    });
    let result=data.join("validation").join(&subject).join(&run).join("result.json");
    row=history::save(&data,row)?;
    let fixture=Context {root,data,work:work.to_owned(),
        inventory:json!({"Subjects":inventory["Subjects"],"Packages":[]}),
        request:json!({"host":"windows","target":target,"suffix":".exe","rust":rust,"output":output})};
    let status=||->Result<String>{Ok(string(&receipts::stale(&fixture)?[subject.as_str()])?.to_owned())};
    let matched=status()?;
    require!(matched=="current","matched upstream receipt refused: {matched}");
    let mut observations=json!({"matched":matched});
    for (stream,path,original) in [("stdout",&stdout,stdout_bytes.as_slice()),("stderr",&stderr,stderr_bytes.as_slice())]{
        fs::write(path,b"altered stream\n")?;
        observations[stream]=json!(status()?);
        fs::write(path,original)?;
    }
    require!(status()?=="current","restored upstream streams did not recover");
    fs::write(&cargo,b"replacement Cargo executable")?;
    observations["cargoReplaced"]=json!(status()?);
    fs::write(&cargo,cargo_bytes)?;
    require!(status()?=="current","restored upstream Cargo executable did not recover");
    let original_command=row["cargoCommand"].clone();
    row["cargoCommand"][1]=json!("build");
    fs::write(&result,serde_json::to_vec_pretty(&row)?)?;
    observations["wrongCommand"]=json!(status()?);
    row["cargoCommand"]=original_command;
    fs::write(&result,serde_json::to_vec_pretty(&row)?)?;
    require!(status()?=="current","restored upstream Cargo arguments did not recover");
    row["cargoExitCode"]=json!(101);
    fs::write(&result,serde_json::to_vec_pretty(&row)?)?;
    observations["nonzeroCargo"]=json!(status()?);
    Ok(observations)
}
fn upstream_check_staleness(inventory:&V,work:&Path)->Result<V>{
    for subject in ["workspace/upstream-check","workspace/upstream-check/unknown"] {
        require!(!history::allowed(inventory,subject),"unexpected upstream history subject: {subject}");
    }
    let role_scope=["-p","wreckshop","--all-targets","--no-default-features"];
    let subjects:[(&str,&str,&[&str],&str);4]=[
        ("workspace","check",&["--workspace"],"default"),
        ("client","check",&role_scope,"client,dev-remote,dev-dynamic-linking,steam,gameplay-trial,test-incompatible-client"),
        ("server","check",&role_scope,"server,gameplay-trial"),
        ("dev","test",&["-p","wreckshop"],"dev-remote,dev-dynamic-linking"),
    ];
    let mut observations=json!({});
    for (selector,operation,scope,features) in subjects {
        observations[selector]=upstream_check_subject(inventory,&work.join(selector),selector,operation,scope,features)?;
    }
    Ok(observations)
}

fn ten_success_retirement(ctx: &Context, data: &Path) -> Result<V> {
    let mut runs = Vec::new();
    let mut receipt_finished_at = String::new();
    for minute in 0..15 {
        let name = claim(data, &[TEST], &format!("2025-12-27_12-{minute:02}-00"), "")?;
        fixture(data, TEST, &name, 0, false)?;
        let receipt = data.join("validation").join(TEST).join(&name).join("result.json");
        let mut row = read(&receipt)?;
        row["finishedAt"] = if minute == 14 {
            receipt_finished_at = now().to_rfc3339_opts(chrono::SecondsFormat::Micros, true);
            json!(receipt_finished_at)
        } else {
            json!(format!("2025-12-27T12:{minute:02}:15Z"))
        };
        fs::remove_file(&receipt)?;
        publish(&receipt, &row)?;
        runs.push(name);
    }
    let current = &runs[14];
    let mut result = history::timed_retention(ctx, data, &[TEST], current, 5)?;
    require!(result["run"] == json!(current) && result["subjects"] == json!([TEST])
        && result["elapsedMicros"].as_u64().is_some(), "missing bound retirement timing");
    mirrors(data, TEST, &runs[..10], false)?;
    mirrors(data, TEST, &runs[10..], true)?;
    let receipt = read(data.join("validation").join(TEST).join(current).join("result.json"))?;
    require!(receipt["finishedAt"] == json!(receipt_finished_at), "current receipt changed");
    result["receiptFinishedAt"] = receipt["finishedAt"].clone();
    Ok(result)
}

fn exercise(ctx:&Context,id:&str,data:&Path)->Result<V>{
    if id == "ten-success-retirement-timing" { return ten_success_retirement(ctx, data); }
    if id=="concurrent-claims" {return concurrent(data)}
    if id=="missing-start-signal" {
        require!(worker(data,"timeout",0).unwrap_err().to_string()=="start signal timed out" &&
            data.join("timeout.ready").exists() && !data.join("tmp/run-claims").exists(),"worker crossed a closed gate");
        return Ok(json!({"claims":0}))
    }
    if id=="terminal-receipts" {
        let other=claim(data,&[GUEST],"2025-12-27_12-00-00","foreign")?;
        require!(history::save(data,json!({"run":other,"subject":TEST,"startedAt":"2025-12-27T12:00:00Z",
            "exitCode":1,"result":"fail"})).is_err() && !data.join("validation").join(TEST).join(other).exists(),
            "another subject used the reserved claim");
        let mut states=vec![];
        for code in [json!(0),json!(7),json!(130),json!(-1073741510),json!("0"),json!([0])] {
            let n=claim(data,&[TEST],"2025-12-27_12-00-00","exit-code")?;
            history::save(data,json!({"run":n,"subject":TEST,"source":{},"platform":"fixture","command":["fixture"],
                "startedAt":"2025-12-27T12:00:00Z","exitCode":code,"result":"pass"}))?;
            let saved=read(data.join("validation").join(TEST).join(n).join("result.json"))?;
            require!(saved["exitCode"]==code,"lost exit code");
            states.push(saved["result"].clone());
        }
        return Ok(json!({"states":states}))
    }
    let mut names=vec![];
    for i in 0..8 {
        let t=format!("2025-12-27_12-{i:02}-00");
        let label=if i%2==1 {"history-check"}else{""};
        let n=claim(data,&[TEST,GUEST,BUILD],&t,label)?;
        require!(n==if label.is_empty(){t}else{format!("{t}-{label}")},"wrong initial name");
        names.push(n);
    }
    names[5]="2025-12-27T12-05-00.000Z-1234abcd-history-check".into();
    match id {
        "labeled-collisions"=>{
            fixture(data,TEST,&names[7],7,false)?;
            Ok(json!({"next":claim(data,&[TEST],"2025-12-27_12-07-00","history-check")?}))
        }
        "stale-claims"=>{
            let t="2025-12-27_11-00-00";
            claim(data,&[TEST],t,"")?;
            require!(claim(data,&[TEST],t,"")?==format!("{t}_02"),"stale name reused");
            fixture(data,TEST,t,0,false)?;
            let active=claim(data,&[TEST,GUEST],"2025-12-27_11-00-01","")?;
            fixture(data,TEST,&active,1,false)?;
            let fresh=claim(data,&[TEST],"2025-12-27_13-00-09","")?;
            let folder=data.join("tmp/run-claims");
            fs::write(folder.join("notes.txt"),"not a claim")?;
            for name in [t,active.as_str(),"notes.txt"] {
                fs::OpenOptions::new().write(true).open(folder.join(name))?.set_modified(SystemTime::now()-Duration::from_secs(172800))?;
            }
            let result=retain(ctx,data,&[TEST,GUEST],&names[6],5)?;
            require!(!folder.join(t).exists() && folder.join(active).is_file() && folder.join(fresh).is_file() &&
                folder.join("notes.txt").is_file(),"wrong claim trimming");
            Ok(result)
        }
        "list-isolation"=>{
            let mut observations=vec![];
            for (s,first) in [("workspace/consumers",false),("workspace/target",true)] {
                for (i,n) in names[..7].iter().enumerate(){fixture(data,s,n,i,(i>0)!=first)?}
                observations.push(retain(ctx,data,&[s],&names[6],5)?);
                mirrors(data,s,&names[..1],true)?;mirrors(data,s,&names[1..2],false)?;mirrors(data,s,&names[2..7],true)?;
            }
            Ok(json!(observations))
        }
        "retain-two-completions"|"default-retention"|"subject-eligibility"=>{
            let (subjects,keep)=match id {
                "retain-two-completions"=>(vec![TEST,GUEST,BUILD],2),
                "default-retention"=>(vec![GUEST,BUILD],5),
                _=>(vec![DISCOVERY,UNKNOWN],5)
            };
            for s in &subjects {for i in [6,0,5,1,4,2,3] {fixture(data,s,&names[i],i,false)?}}
            if keep==2 {
                fixture(data,TEST,&names[7],7,false)?;
                names.push(claim(data,&[TEST],"2025-12-27_11-59-00","broken-receipt")?);
                fixture(data,TEST,&names[8],8,false)?;
            }
            let selected=if id=="subject-eligibility" {&subjects[..]} else {&subjects[..1]};
            let result=retain(ctx,data,selected,&names[if keep==2{7}else{6}],keep)?;
            mirrors(data,subjects[0],&names[..7-keep],false)?;
            mirrors(data,subjects[0],&names[7-keep..if keep==2{9}else{7}],true)?;
            for s in &subjects[1..]{mirrors(data,s,&names[..7],true)?}
            if keep==2 {
                let older="2025-12-27_12-00-01_99";
                let newer="2025-12-27_12-00-01_100";
                fixture(data,DISCOVERY,older,4,false)?;
                fixture(data,DISCOVERY,newer,1,false)?;
                retain(ctx,data,&[DISCOVERY],&names[6],1)?;
                require!(history::latest(data,DISCOVERY)?==newer,"retention hid a newer failure");
                fixture(data,DISCOVERY,"2025-12-27_12-00-01-other",2,false)?;
                retain(ctx,data,&[DISCOVERY],&names[6],1)?;
                require!(history::latest(data,DISCOVERY).is_err(),"retention erased ambiguity");
            }
            Ok(result)
        }
        _=>Err("unknown history case".into()),
    }
}
pub fn run(ctx:&Context,id:&str,spec:&V)->Result<V>{
    let data=ctx.work.join("history");
    fs::create_dir(&data)?;
    let actual=if id=="upstream-check-staleness" {upstream_check_staleness(&ctx.inventory,&data)?} else {exercise(ctx,id,&data)?};
    let mut compared = actual.clone();
    if id == "ten-success-retirement-timing" {
        let counts = compared.as_object_mut().ok_or("invalid retention observation")?;
        counts.remove("elapsedMicros");
        counts.remove("receiptFinishedAt");
    }
    require!(compared==spec["expect"],"history {id} got {actual}, expected {}",spec["expect"]);
    Ok(actual)
}
