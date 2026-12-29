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
fn upstream_check_staleness(work:&Path)->Result<V>{
    let root=work.join("checkout");
    let data=root.join(".data");
    let subject="workspace/upstream-check/workspace";
    let run="2025-12-27_12-00-00";
    let target="x86_64-pc-windows-msvc";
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
    for (file,bytes) in [(rust_pin.as_str(),r#"{"Version":"1.101.0","Target":"x86_64-pc-windows-msvc"}"#),
        (package_pin.as_str(),"[]")] {
        let path=root.join(file);
        fs::write(&path,bytes)?;
        inputs.insert(file.to_owned(),digest(&path)?);
    }
    let logs=data.join("logs").join(subject).join(run);
    directory(&logs)?;
    let stdout=logs.join("cargo.stdout");
    let stderr=logs.join("cargo.stderr");
    let stdout_bytes=b"fixture Cargo stdout\n";
    let stderr_bytes=b"";
    fs::write(&stdout,stdout_bytes)?;
    fs::write(&stderr,stderr_bytes)?;
    let output=data.join("build");
    let target_dir=output.join("upstream-check/workspace");
    directory(&target_dir)?;
    let rust=data.join("tools/rust").join(format!("1.101.0-{target}"));
    let cargo=rust.join("bin/cargo.exe");
    let output_lock=data.join("locks/native-products.lock");
    let mut row=json!({
        "schema":1,"run":run,"subject":subject,"offline":true,"platform":target,"arch":"x86_64",
        "startedAt":"2025-12-27T12:00:00Z","finishedAt":"2025-12-27T12:00:01Z",
        "stage":"upstream-check","exitCode":0,"cargoExitCode":0,"result":"pass",
        "source":{"commit":"0123456789abcdef0123456789abcdef01234567","diffSha256":sha(b""),
            "rustPinSha256":inputs[&rust_pin],"toolPinsSha256":inputs[&package_pin]},
        "cargoLockSha256":inputs["Cargo.lock"],"workspaceManifestSha256":inputs["Cargo.toml"],
        "inputPaths":input_paths,"inputs":inputs,
        "command":["xmake","ws","--offline","upstream-check","workspace"],
        "cargoCommand":["cargo","check","--locked","--offline","--target",target,"--target-dir",target_dir,"--workspace"],
        "cargoProgram":cargo,"targetDirectory":target_dir,"outputLock":output_lock,
        "build":{"target":target,"role":"upstream-check","features":"default","compiler":"rustc fixture","linker":"LLD fixture"},
        "required":["compiler","linker"],
        "logFiles":{"stdout":stdout,"stderr":stderr},"logs":{"stdout":sha(stdout_bytes),"stderr":sha(stderr_bytes)}
    });
    let result=data.join("validation").join(subject).join(run).join("result.json");
    publish(&result,&row)?;
    let fixture=Context {root,data,work:work.to_owned(),
        inventory:json!({"Subjects":[{"Id":subject,"State":"current"}],"Packages":[]}),
        request:json!({"host":"windows","target":target,"suffix":".exe","rust":rust,"output":output})};
    let status=||->Result<String>{Ok(string(&receipts::stale(&fixture)?[subject])?.to_owned())};
    let matched=status()?;
    require!(matched=="current","matched upstream receipt refused: {matched}");
    let mut observations=json!({"matched":matched});
    for (stream,path,original) in [("stdout",&stdout,stdout_bytes.as_slice()),("stderr",&stderr,stderr_bytes.as_slice())]{
        fs::write(path,b"altered stream\n")?;
        observations[stream]=json!(status()?);
        fs::write(path,original)?;
    }
    require!(status()?=="current","restored upstream streams did not recover");
    row["cargoExitCode"]=json!(101);
    fs::write(&result,serde_json::to_vec_pretty(&row)?)?;
    observations["nonzeroCargo"]=json!(status()?);
    Ok(observations)
}
fn exercise(ctx:&Context,id:&str,data:&Path)->Result<V>{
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
    let actual=if id=="upstream-check-staleness" {upstream_check_staleness(&data)?} else {exercise(ctx,id,&data)?};
    require!(actual==spec["expect"],"history {id} got {actual}, expected {}",spec["expect"]);
    Ok(actual)
}
