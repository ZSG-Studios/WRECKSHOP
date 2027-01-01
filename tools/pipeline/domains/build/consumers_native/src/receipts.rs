use super::*;
#[path="outputs.rs"] mod outputs;
const SUBJECT:&str="workspace/consumers-built";
const COUNTS:[(&str,i64);5]=[("expected",7),("executed",7),("passed",7),("failed",0),("skipped",0)];
pub fn checks()->[&'static str;7]{["artifacts-current","exports-built","no-build-paths","startup-catalog","startup-worker","adapter-bytes","validator-refuses"]}
pub fn drift(subject:&str,before:&BTreeSet<&str>,after:&BTreeSet<&str>)->Result<bool>{
    require!(matches!(subject,"workspace/consumers"|"workspace/target"|"workspace/consumers-built"),"not checkout evidence");
    Ok(before!=after)
}
fn read_result(file:&Path,subject:&str,run:&str)->Result<V>{
    require!(file.file_name().is_some_and(|n|n=="result.json"),"wrong terminal receipt name");
    ordinary(file)?;
    let value=read(file)?;
    history::owner(&value)?;
    let start=history::timestamp(&value["startedAt"])?;
    let end=history::timestamp(&value["finishedAt"])?;
    let stamp=history::stamp(run)?.0;
    let rounded=if run.as_bytes().get(10)==Some(&b'T'){start.naive_utc().with_nanosecond(start.nanosecond()/1000000*1000000)}
        else{start.naive_utc().with_nanosecond(0)};
    require!(rounded==Some(stamp)&&end>=start&&end<=now(),"inconsistent receipt timestamps");
    require!(value["run"]==run&&value["subject"]==subject&&value["exitCode"].as_i64()==Some(0)&&value["result"]=="pass",
        "incomplete or unsuccessful attempt {subject}/{run}");
    let command=array(&value["command"])?;
    let launcher=command.len()>=3&&command[0]=="xmake"&&command[1]=="ws";
    let workspace=matches!(subject,"workspace/build"|"workspace/test")&&command.len()>1&&command[0]=="cargo"&&command[1]==subject.trim_start_matches("workspace/");
    require!((launcher||workspace)&&command.iter().all(V::is_string),"unknown receipt producer");
    Ok(value)
}
fn latest(root:&Path,subject:&str)->Result<(PathBuf,V,String)>{
    let name=history::latest(root,subject)?;
    let p=root.join("validation").join(subject).join(&name).join("result.json");
    let hash=digest(&p)?;
    let row=read_result(&p,subject,&name)?;
    require!(history::latest(root,subject)?==name&&digest(&p)?==hash,"attempt changed");
    Ok((p,row,hash))
}
fn pin_path(ctx:&Context,which:&str)->Result<PathBuf>{
    let host=string(&ctx.request["host"])?;safe(host)?;
    let folder=ctx.root.join("tools/pipeline/backends").join(host);
    let file=folder.join(format!("{which}.json"));
    Ok(if host!="windows" && !file.try_exists()? {folder.join("toolchain.json")} else {file})
}
fn pin(ctx:&Context,which:&str)->Result<String>{
    digest(&pin_path(ctx,which)?)
}
fn expand(root:&Path,path:&Path,files:&mut BTreeSet<String>)->Result<()>{
    ordinary(path)?;
    if path.is_dir(){
        for item in fs::read_dir(path)?{expand(root,&item?.path(),files)?}
    }else{
        files.insert(path.strip_prefix(root)?.to_str().ok_or("invalid input path")?.replace('\\',"/"));
    }
    Ok(())
}
const TEST_INPUTS:[&str;2]=["tools/pipeline/domains/verification/discovery/cargo.lua",
    "tools/pipeline/domains/verification/discovery/fixture.lua"];
fn workspace_roots(row:&V,host:&str)->Result<()> {
    let backend=format!("tools/pipeline/backends/{host}");
    let mut paths=vec!["Cargo.toml","Cargo.lock",".cargo","engine","game","tools/addons/dotnet/pack",
        "tools/pipeline/core","tools/pipeline/domains/build",backend.as_str(),"tools/tests/expected.json",
        "xmake.lua","tools/pipeline/domains/daybreak/native","addons","experiences"];
    match string(&row["subject"])? {
        "workspace/build"=>(),
        "workspace/test"=>paths.extend(TEST_INPUTS),
        name @ ("workspace/test-worker"|"workspace/test-world"|"workspace/test-server-ungrouped")=>{
            paths=vec!["Cargo.toml","Cargo.lock",".cargo","game","engine","sdk","addons","experiences",
                "tools/pipeline/core","tools/pipeline/domains/build"];
            paths.extend(TEST_INPUTS);
            paths.extend([backend.as_str(),"tools/tests/expected.json","xmake.lua"]);
            if name=="workspace/test-server-ungrouped" {paths.push("tools/pipeline/domains/daybreak/native");}
        },
        name if name.starts_with("workspace/upstream-check/")=>{
            paths=vec!["Cargo.toml","Cargo.lock",".cargo","engine","game","addons","experiences",
                "tools/addons/dotnet/pack","tools/pipeline/core","tools/pipeline/domains/build",
                "tools/pipeline/domains/daybreak/native",backend.as_str(),"tools/tests/expected.json","xmake.lua"];
            if host=="windows" {paths.push("tools/windows/zig.rs");}
        },
        "game/runtime/addon-worker/build"=>paths=vec!["Cargo.lock","Cargo.toml",".cargo","game/runtime/addon-worker",
            "game/runtime/bindings","engine/wasmtime","tools/pipeline/core","tools/pipeline/domains/build"],
        name if name.starts_with("workspace/test-server/")=>paths=vec!["Cargo.toml","Cargo.lock",".cargo","game",
            "engine","addons","experiences","tools/pipeline","tools/tests/expected.json","tools/tests/server-groups.json",
            "tools/tests/suites/native-rust-server","xmake.lua"],
        _=>return Ok(())
    }
    require!(row["inputPaths"]==json!(paths),"workspace input inventory differs");
    Ok(())
}
fn current_snapshot(ctx:&Context,row:&V)->Result<()>{
    workspace_roots(row,string(&ctx.request["host"])?)?;
    require!(row["platform"]==ctx.request["target"] && row["source"]["rustPinSha256"]==pin(ctx,"rust")? &&
        row["source"]["toolPinsSha256"]==pin(ctx,"packages")?,"platform or pins changed");
    let map=row["inputs"].as_object().ok_or("no inputs")?;
    require!(!map.is_empty(),"empty input map");
    let mut files=BTreeSet::new();
    for path in array(&row["inputPaths"])?{
        let name=string(path)?;
        safe(name)?;
        expand(&ctx.root,&ctx.root.join(name),&mut files)?;
    }
    require!(files.len()==map.len()&&files.iter().all(|f|map.contains_key(f)),"input membership changed");
    let subject=string(&row["subject"])?;
    for (path,expected) in map {
        safe(path)?;
        let file=ctx.root.join(path);
        let actual=if subject=="website/build"{outputs::single_hash(&file)?}else{digest(&file)?};
        require!(actual.eq_ignore_ascii_case(string(expected)?),"stale input: {path}");
    }
    Ok(())
}
// Reconstruct the producer's exact Cargo selection from the current checkout.
// The history registry lists subjects, while expected.json owns the libtest names.
fn cargo_cases(inventory:&V,role:&str,host:&str)->Result<BTreeSet<String>>{
    let units=&inventory["UnitTests"];
    let mut names=BTreeSet::new();
    let mut append=|binary:&str,rows:&V,common:bool|->Result<()>{
        let cases=array(rows)?;
        require!(!cases.is_empty(),"empty package selection for {binary}");
        for case in cases {
            let name=string(case)?;
            if common {
                if name.starts_with("client::"){continue}
                require!(name.starts_with("runtime::")||name.starts_with("shared::")||name.starts_with("tests::"),
                    "unclassified common test {name}");
            }
            require!(!name.trim().is_empty()&&names.insert(format!("{binary}: {name}")),"invalid or repeated package test {name}");
        }
        Ok(())
    };
    match role {
        "test"=>{
            for (binary,rows) in units.as_object().ok_or("missing workspace unit inventory")? {
                append(binary,rows,false)?;
            }
            let mut groups=BTreeSet::new();
            for value in array(&inventory["HostUnitGroups"][host])? {
                let group=string(value)?;
                require!(groups.insert(group),"repeated workspace group {group}");
                append("wreckshop",&inventory[group],false)?;
            }
            require!(groups.contains("SharedPeerWireUnitTests"),"missing shared peer wire group");
        },
        "test-worker"=>for binary in ["wreckshop_worker","cli"] {append(binary,&units[binary],false)?;},
        "test-world"=>for binary in ["wreckshop_world","world"] {append(binary,&units[binary],false)?;},
        "test-server"=>{
            require!(matches!(host,"linux"|"macos"),"ungrouped server tests require a Unix host");
            let profile=&inventory[string(&inventory["NativeServerUnitTestsByHost"][host])?];
            append("wreckshop",&units["wreckshop"],true)?;
            for group in array(&profile["groups"])? {append("wreckshop",&inventory[string(group)?],false)?;}
            append("wreckshop",&profile["individual"],false)?;
        },
        _=>return Err("unknown native package".into())
    }
    Ok(names)
}

fn workspace_cargo_command(action:&str,features:&V)->Result<V>{
    match string(features)? {
        "default"=>Ok(json!(["cargo",action,"--workspace","--locked","--offline"])),
        "default,steam"=>Ok(json!(["cargo",action,"--workspace","--features","wreckshop/steam","--locked","--offline"])),
        _=>Err("unknown workspace features".into())
    }
}

fn cargo_receipt(ctx:&Context,row:&V)->Result<()>{
    let (role,package)=match string(&row["subject"])? {
        "workspace/test"=>("test",None),
        "workspace/test-worker"=>("test-worker",Some("wreckshop-worker")),
        "workspace/test-world"=>("test-world",Some("wreckshop-world")),
        "workspace/test-server-ungrouped"=>("test-server",Some("wreckshop")),
        _=>return Err("unknown Cargo test subject".into())
    };
    let build=&row["build"];
    let host=string(&ctx.request["host"])?;
    let target=string(&ctx.request["target"])?;
    safe(target)?;
    let output=if host=="linux" && role=="test-world" {
        // This harness has its own Cargo target root, separate from the headless suite.
        let world=ctx.data.join("target/world");
        ordinary(&world)?;
        require!(world.is_dir(),"missing Linux world output directory");
        world
    }else{outputs::native_root(ctx)?};
    require!(slot::primary()&&row["schema"]==1&&row["offline"]==true&&build["role"]==role&&
        build["target"]==target&&row["platform"]==target,"changed Cargo test role or target for {role}");
    let source="tools/tests/expected.json";
    let bytes=fs::read(ctx.root.join(source))?;
    require!(row["inputs"][source]==sha(&bytes),"Cargo inventory changed during review");
    let cases=cargo_cases(&serde_json::from_slice(&bytes)?,role,host)?;
    let deps=if let Some(package)=package {
        let server=role=="test-server";
        let mut cargo=json!(["cargo","test","--locked","--offline","--target",target,"--target-dir",output,"-p",package]);
        if server {
            cargo.as_array_mut().ok_or("invalid Cargo command")?.extend([json!("--no-default-features"),json!("--features"),json!("server")]);
        }
        let launcher=array(&row["command"])?;
        // Windows package routes accept no selector or command-specific options.
        let launcher_matches=if host=="windows" {
            row["command"]==json!(["xmake","ws",role,"--offline"])
        }else{
            launcher.len()>=4&&launcher[0]=="xmake"&&launcher[1]=="ws"&&launcher[2]==role&&
                launcher[launcher.len()-1]=="--offline"
        };
        require!(launcher_matches&&row["stage"]==role&&row["cargoCommand"]==cargo&&
            row["cargoExitCode"].as_i64()==Some(0)&&
            build["features"]==(if server {"server, no default features"} else {"default"})&&
            build["linkerSha256"]==digest(Path::new(string(&ctx.request["linker"])?))?,
            "changed package command or linker for {role}");
        let names:Vec<_>=cases.iter().map(String::as_str).collect();
        require!(row["cases"]==json!(names)&&row["caseSha256"]==sha(names.join("\n")),"changed package case selection");
        output.join(target).join("debug/deps")
    }else{
        let command=workspace_cargo_command("test",&build["features"])?;
        require!(row["command"]==command&&row["stage"]=="catalog","changed or incomplete workspace test command");
        output.join("debug/deps")
    };
    let total=cases.len();
    require!(total>0&&row["counts"]==json!({"expected":total,"executed":total,"passed":total})&&
        (row["skipped"]==json!([])||row["skipped"]==json!({}))&&row.get("error").is_none()&&
        row.get("success").is_none_or(|value|value.as_bool()==Some(true))&&
        ["failed","ignored","blocked","cancelled","diagnostic","incomplete","unstarted"].iter()
            .all(|key|row.get(*key).is_none_or(|value|value.as_bool()==Some(false)||value.as_u64()==Some(0))),
        "incomplete Cargo test verdict");
    outputs::cargo_harnesses(ctx,row,&cases,&deps,package)
}

fn upstream_check_receipt(ctx:&Context,row:&V,subject:&str,selector:&str)->Result<()> {
    let (operation,features)=match selector {
        "workspace"=>("check","default"),
        "client"=>("check","client,dev-remote,dev-dynamic-linking,steam,gameplay-trial,test-incompatible-client"),
        "server"=>("check","server,gameplay-trial"),
        "dev"=>("test","dev-remote,dev-dynamic-linking"),
        _=>return Err("unknown upstream check subject".into()),
    };
    let target=string(&ctx.request["target"])?;
    let build=&row["build"];
    require!(slot::primary()&&row["schema"]==1&&row["offline"]==true&&
        row["stage"]=="upstream-check"&&build["role"]=="upstream-check"&&
        row["platform"]==target&&build["target"]==target&&build["features"]==features&&
        row["command"]==json!(["xmake","ws","--offline","upstream-check",selector]),
        "changed upstream check command, role or target for {selector}");
    require!(row["result"]=="pass"&&row["exitCode"].as_i64()==Some(0)&&
        row["cargoExitCode"].as_i64()==Some(0)&&row.get("error").is_none(),
        "unsuccessful upstream Cargo terminal for {selector}");
    for (field,input) in [("workspaceManifestSha256","Cargo.toml"),("cargoLockSha256","Cargo.lock")] {
        require!(string(&row[field])?==string(&row["inputs"][input])?,
            "changed upstream check {input} pin");
    }

    let output=outputs::native_root(ctx)?.join("upstream-check").join(selector);
    let lock=ctx.data.join("locks/native-products.lock");
    let suffix=string(&ctx.request["suffix"])?;
    let program=Path::new(string(&ctx.request["rust"])?).join("bin").join(format!("cargo{suffix}"));
    require!(Path::new(string(&row["targetDirectory"])?)==output.as_path()&&
        Path::new(string(&row["outputLock"])?)==lock.as_path()&&
        Path::new(string(&row["cargoProgram"])?)==program.as_path(),
        "changed upstream check program, output or lock for {selector}");
    require!(row["cargoProgramSha256"]==digest(&program)?,
        "changed upstream Cargo executable for {selector}");

    // Compare the path argument as a host path so Windows slash spelling does
    // not affect identity. The command and all other arguments must match.
    let argv=array(&row["cargoCommand"])?;
    let output_arg=string(argv.get(7).ok_or("missing upstream Cargo target directory")?)?;
    require!(Path::new(output_arg)==output.as_path(),"changed upstream Cargo target directory");
    let mut expected=vec!["cargo",operation,"--locked","--offline","--target",target,"--target-dir",output_arg];
    match selector {
        "workspace"=>expected.push("--workspace"),
        "dev"=>expected.extend(["-p","wreckshop","--features",features]),
        _=>expected.extend(["-p","wreckshop","--all-targets","--no-default-features","--features",features]),
    }
    require!(row["cargoCommand"]==json!(expected),"changed upstream Cargo arguments for {selector}");

    let run=string(&row["run"])?;
    history::stamp(run)?;
    let logs=ctx.data.join("logs").join(subject).join(run);
    for key in ["stdout","stderr"] {
        let file=logs.join(format!("cargo.{key}"));
        require!(Path::new(string(&row["logFiles"][key])?)==file.as_path(),
            "wrong retained upstream Cargo {key} path");
        require!(row["logs"][key]==outputs::single_hash(&file)?,
            "changed retained upstream Cargo {key}");
    }
    Ok(())
}
fn current_inputs(ctx:&Context,row:&V)->Result<()>{
    current_snapshot(ctx,row)?;
    let subject=string(&row["subject"])?;
    if matches!(subject,"workspace/test"|"workspace/test-worker"|"workspace/test-world"|"workspace/test-server-ungrouped"){
        return cargo_receipt(ctx,row)
    }
    if let Some(selector)=subject.strip_prefix("workspace/upstream-check/") {
        return upstream_check_receipt(ctx,row,subject,selector)
    }
    if subject.starts_with("workspace/test-server/") {outputs::harnesses(ctx,row)?;}
    if subject=="website/build" {outputs::website(ctx,row)?;}
    if matches!(row["subject"].as_str(),Some("workspace/build"|"game/runtime/addon-worker/build")){
        if subject=="workspace/build"&&ctx.request["host"]=="windows" {
            let build=&row["build"];
            require!(row["schema"]==1&&row["offline"]==true&&row["stage"]=="build"&&
                build["role"]=="build"&&build["target"]==row["platform"]&&
                row["command"]==workspace_cargo_command("build",&build["features"])?,
                "changed or incomplete Windows workspace build command");
        }
        let folder=outputs::native_root(ctx)?.join("debug");
        let programs:&[&str]=if subject=="workspace/build" {&["wreckshop","wreckshop-worker","wreckshop-dotnet-pack"]}else{&["wreckshop-worker"]};
        for &name in programs{
            let binary=folder.join(format!("{name}{}",string(&ctx.request["suffix"])?));
            require!(row["build"]["artifacts"][name]==digest(&binary)?,"changed output {name}");
        }
        if subject=="workspace/build" {outputs::private_helper(ctx,row,&folder)?;}
    }
    if matches!(row["subject"].as_str(),Some("workspace/consumers"|"workspace/target")){
        let map=row["inputs"].as_object().ok_or("no inputs")?;
        let files=consumers::sources(ctx)?;
        require!(!drift(string(&row["subject"])?,&map.keys().map(String::as_str).collect(),&files.iter().map(String::as_str).collect())?,"checkout coverage changed");
    }
    Ok(())
}
pub fn selected_workspace(ctx:&Context,row:&V)->Result<()> {
    workspace_snapshot(ctx,row,None)
}
fn workspace_snapshot(ctx:&Context,row:&V,verified_test:Option<&V>)->Result<()> {
    require!(!slot::primary()&&row["schema"]==1&&row["result"]=="pass"&&row["exitCode"].as_i64()==Some(0)
        &&row["offline"]==true&&row["arch"]=="x86_64"&&row["validationSlot"]==ctx.request["slot"]&&row["validationJob"]==ctx.request["job"],
        "invalid selected workspace result");
    let action=match string(&row["subject"])? {
        "workspace/build"=>"build",
        "workspace/test"=>"test",
        _=>return Err("unrecognized selected workspace subject".into())
    };
    let run=string(&row["run"])?;
    history::stamp(run)?;
    require!(run.len()<=71&&run.as_bytes().get(10)==Some(&b'_'),"invalid selected workspace run");
    require!(history::latest(&ctx.data,string(&row["subject"])?)?==run,"selected workspace attempt superseded");
    require!(row["command"]==json!(["cargo",action,"--workspace","--locked","--offline"])
        &&row["build"]["role"]==action&&row["build"]["features"]=="default"
        &&row["cargoLockSha256"]==digest(&ctx.root.join("Cargo.lock"))?
        &&row["workspaceManifestSha256"]==digest(&ctx.root.join("Cargo.toml"))?,
        "unexpected selected workspace producer or manifest");
    workspace_roots(row,"windows")?;
    if let Some(test)=verified_test {
        // The current test has just hashed the whole build inventory plus these
        // two test-only roots. Compare every sealed source without reading
        // the engine tree a second time.
        require!(action=="build"&&test["subject"]=="workspace/test"&&test["platform"]==row["platform"]&&
            ["rustPinSha256","toolPinsSha256"].iter().all(|&k|row["source"][k]==test["source"][k]),
            "selected workspace pin mismatch");
        let original=row["inputs"].as_object().ok_or("missing sealed inputs")?;
        let current=test["inputs"].as_object().ok_or("missing test inputs")?;
        let mut count=0;
        for (key,value) in current {
            if TEST_INPUTS.iter().any(|&p|key==p||key.strip_prefix(p).is_some_and(|s|s.starts_with('/'))){continue}
            require!(original.get(key)==Some(value),"selected build input differs: {key}");
            count+=1;
        }
        require!(count==original.len(),"unexpected sealed build inputs");
    }else{
        current_snapshot(ctx,row)?;
    }
    outputs::selected_images(ctx,row)
}
pub fn selected_build(ctx:&Context,run:&str,seal:&str,verified_test:&V)->Result<V>{
    let (file,row,hash)=latest(&ctx.data,"workspace/build")?;
    private_file(&file)?;
    require!(row["run"]==run&&hash==seal,"wrong selected build receipt");
    workspace_snapshot(ctx,&row,Some(verified_test))?;
    require!(digest(&file)?==hash&&history::latest(&ctx.data,"workspace/build")?==run,
        "selected build receipt changed");
    Ok(row)
}
fn selection(command:&V,language:&str,catalog:&V)->Result<()>{
    let args=array(command)?.iter().map(string).collect::<Result<Vec<_>>>()?;
    require!(args.starts_with(&["xmake","ws"]),"unknown guest launcher");
    let action=*args.get(2).ok_or("missing action")?;
    require!(matches!(action,"addons"|"check"|"check-addon"|"abi"|"package"),"wrong guest command");
    let mut i=3;
    if action=="check-addon" || action=="package" && args.get(i).is_some_and(|arg|!arg.starts_with('-')){
        require!(args.get(i).is_some_and(|s|*s==format!("movement-{language}")),"wrong addon selector");i+=1;
    }
    let mut seen=BTreeSet::new();
    for opt in &args[i..] {
        let (key,value)=opt.split_once('=').unwrap_or((opt,""));
        require!(seen.insert(key),"repeated flag");
        match key{
            "--language" if matches!(action,"addons"|"check"|"package")=>{
                let target=array(&catalog["Targets"])?.iter().find(|x|x["Id"]==language).ok_or("no such language")?;
                require!(value.split(',').any(|v|["Id","Alias","Name"].iter().any(|&k|target[k].as_str().is_some_and(|s|s.eq_ignore_ascii_case(v.trim())))),"wrong language");
            },
            "--offline"|"--rebuild" if value.is_empty()=>{},
            "--keep" if value.parse::<u32>()?>0=>{},
            "--label" if !value.is_empty()=>{},
            _=>return Err("unrecognized guest selector".into())
        }
    }
    Ok(())
}
fn tools(ctx:&Context,language:&str,row:&V)->Result<()>{
    require!(row["source"]["rustPinSha256"]==pin(ctx,"rust")?&&row["source"]["toolPinsSha256"]==pin(ctx,"packages")?,"guest pins differ");
    let llvm="23.1.6 (https://github.com/llvm/llvm-project 5b10d2d74929eae78912771222c9855af97496f4)";
    let builtin="missing: the linker is built into the compiler and reports no version";
    let (cc,ld):(String,String)=match language{
        "rust"=>("rustc 1.101.0 (4fe83d837 2026-12-22)".into(),"LLD 23.1.8 (https://github.com/rust-lang/llvm-project.git 92e03afdfa564c44fe05fac9cc43180df9a9859d)".into()),
        "c"|"cpp"|"luau"=>(format!("clang version {llvm}"),format!("LLD {llvm}")),
        "csharp"=>("11.0.101".into(),format!("LLD {llvm}")),
        "zig"=>("0.17.1".into(),builtin.into()),
        "odin"=>{
            let exe=Path::new(string(&ctx.request["paths"]["odin"])?).join(format!("odin{}",string(&ctx.request["suffix"])?));
            (format!("{} version dev-2026-12-nightly:0cb00f8",exe.display()),builtin.into())
        },
        "c3"=>("C3 Compiler Version:       0.8.7".into(),builtin.into()),
        "assemblyscript"=>("Version 0.28.21".into(),builtin.into()),
        _=>return Err("missing reviewed tool pair".into())
    };
    require!(row["build"]["compiler"]==cc&&row["build"]["linker"]==ld,"unreviewed guest tools for {language}");
    let keys:&[&str]=match language{
        "rust"=>&["rust"],"c"|"cpp"=>&["wasi"],"zig"=>&["zig"],"odin"=>&["odin"],"c3"=>&["c3"],
        "assemblyscript"=>&["node","asc","binaryen","long"],"luau"=>&["wasi","luau","luauc"],
        "csharp"=>&["rust","dotnet","monowasi","monosdk","monotargets","wasi"],
        _=>return Err("unknown toolset".into())
    };
    require!(row["toolRecords"].as_object().is_some_and(|v|v.len()==keys.len()),"missing SDK records");
    let contract=&ctx.request["contract"][language];
    require!(contract["sdk"]==row["toolRecords"]&&contract.get("sdkError").is_none(),
        "changed SDK inventory for {language}: {}",contract["sdkError"]);
    for &key in keys{
        let root=if key=="rust"{&ctx.request["rust"]}else{&ctx.request["paths"][key]};
        let current=digest(&Path::new(string(root)?).join(".record"))?;
        require!(string(&row["toolRecords"][key])?.eq_ignore_ascii_case(&current),"stale SDK record {key}");
    }
    Ok(())
}
fn worker_evidence(ctx:&Context,row:&V,subject:&str)->Result<()> {
    if !matches!(row["command"][2].as_str(),Some("check"|"check-addon")) {
        require!(row["counts"]==json!({"fixtures":0,"passed":0}) &&
            ["workerSha256","testLogSha256","wireCounts"].iter().all(|&k|row.get(k).is_none()),
            "build-only guest cannot claim worker evidence");
        return Ok(())
    }
    let run=string(&row["run"])?;
    let producer="game/runtime/addon-worker/build";
    let file=ctx.data.join("validation").join(producer).join(run).join("result.json");
    let before=digest(&file)?;
    let worker=read_result(&file,producer,run)?;
    current_snapshot(ctx,&worker)?;
    let binary=outputs::native_root(ctx)?.join("debug").join(format!("wreckshop-worker{}",string(&ctx.request["suffix"])?));
    let logs=ctx.data.join("logs").join(subject).join(run);
    require!(worker["platform"]==row["platform"]&&worker["command"]==row["command"]&&
        worker["build"]["artifacts"]["wreckshop-worker"]==row["workerSha256"]&&row["workerSha256"]==digest(&binary)?&&
        row["counts"]==json!({"fixtures":1,"started":1,"passed":1})&&
        row["wireCounts"]==json!({"accepted":16,"refused":35,"recovered":35})&&
        row["testLogSha256"]==digest(&logs.join("test.log"))?&&digest(&logs.join("worker.stderr"))?==sha(b"")&&
        digest(&file)?==before,"missing or changed worker evidence for {subject}");
    Ok(())
}
pub fn guest(ctx:&Context,p:&built::Product)->Result<V>{
    let lang=&p.language;
    let subject=format!("addons/{lang}/movement");
    let (file,row,digest_before)=latest(&ctx.data,&subject)?;
    let catalog=read(ctx.root.join(consumers::CATALOG))?;
    selection(&row["command"],lang,&catalog)?;
    worker_evidence(ctx,&row,&subject)?;
    require!(row["language"]==*lang&&row["profile"]==p.profile&&row["addon"]==format!("movement-{lang}")&&
        row["platform"]==ctx.request["target"],"guest identity changed");
    tools(ctx,lang,&row)?;
    let required=&ctx.request["contract"][lang.as_str()];
    require!(required["record"].is_string()&&required["record"]==row["inputRecordSha256"]&&required["paths"]==row["inputPaths"],"guest input coverage changed for {lang}");
    current_inputs(ctx,&row)?;
    let map=row["inputs"].as_object().ok_or("missing guest inputs")?;
    require!(map.contains_key(consumers::CATALOG)&&row["recordSha256"]==digest(&ctx.root.join(consumers::CATALOG))?,"catalog changed");
    require!(row["build"]["artifacts"]["module"]==row["moduleSha256"]&&
        row["build"]["artifacts"]["payload"]==row["artifactSha256"],"inconsistent guest build hashes");
    require!(row["artifactSha256"]==digest(&p.payload)?&&row["moduleSha256"]==digest(&p.module)?,"changed guest export for {lang}");
    require!(digest(&file)?==digest_before&&history::latest(&ctx.data,&subject)?==row["run"].as_str().unwrap_or(""),"guest changed during validation");
    Ok(json!({"subject":subject,"run":row["run"],"receipt":digest_before,"command":row["command"],
        "module":row["moduleSha256"],"payload":row["artifactSha256"]}))
}
fn head(ctx:&Context)->Result<String>{
    let value=String::from_utf8(git(&ctx.root,&ctx.request,&["rev-parse","HEAD"])?)?.trim().to_owned();
    require!(value.len()==40&&value.bytes().all(|x|x.is_ascii_hexdigit()),"invalid commit");Ok(value)
}
pub fn fingerprint(ctx:&Context)->Result<V>{
    let mut observed=Vec::new();
    for p in built::products(ctx)? {observed.push(guest(ctx,&p)?);}
    let mut inputs=BTreeMap::new();
    for path in consumers::sources(ctx)? {inputs.insert(path.clone(),digest(&ctx.root.join(&path))?);}
    let work=sha(serde_json::to_vec(&inputs)?);
    let index=sha(git(&ctx.root,&ctx.request,&["ls-files","--stage","-z"])?);
    let changes=sha(git(&ctx.root,&ctx.request,&["diff","--binary","--no-ext-diff","--no-textconv","--","engine"])?);
    let additions=String::from_utf8(git(&ctx.root,&ctx.request,&["ls-files","-z","--others","--exclude-standard","--","engine"])?)?;
    let mut untracked=BTreeMap::new();
    for path in additions.split_terminator('\0'){
        safe(path)?;
        require!(path.starts_with("engine/"),"invalid engine input");
        untracked.insert(path,digest(&ctx.root.join(path))?);
    }
    let engine=sha(serde_json::to_vec(&(changes,untracked))?);
    Ok(json!({"checkout":work,"index":index,"commit":head(ctx)?,"target":ctx.request["target"],
        "engine":engine,"guests":observed,"helper":ctx.request["helper_sha256"],"rustPinSha256":pin(ctx,"rust")?,"toolPinsSha256":pin(ctx,"packages")?}))
}
fn verify(row:&V,frozen:&V)->Result<()>{
    require!(row["source"]==*frozen && row["platform"]==frozen["target"]&&row["build"]["target"]==frozen["target"],"stale source, tool, guest or target");
    require!(row["command"]==json!(["xmake","ws","consumers-built"])&&row["checks"]==json!(checks())&&array(&row["skipped"])?.is_empty(),"invalid built command or cases");
    require!(COUNTS.iter().all(|&(k,n)|row["counts"][k].as_i64()==Some(n)),"incomplete built counts");Ok(())
}
fn attest(ctx:&Context,run:&str)->Result<V>{
    let parent=ctx.data.join("testing").join(SUBJECT).join(run);
    let mut evidence=BTreeMap::new();
    for name in checks(){
        let dir=parent.join(name);
        let result=dir.join("result.json");let observed=dir.join("observed.json");
        let source=ctx.root.join(format!("tools/tests/suites/build-consumers-built/cases/{name}.json"));
        ordinary(&result)?;ordinary(&observed)?;
        let row=read(&result)?;let proof=read(&observed)?;
        require!(proof["nativeImages"]==built::images(ctx,name)?,"native image changed for {name}");
        require!(row["id"]==name && row["suite"]=="build-consumers-built"&&row["scope"]=="suite"&&row["result"]=="pass"&&
            string(&row["source_sha256"])?.eq_ignore_ascii_case(&digest(&source)?)&&proof["id"]==name&&proof["result"]=="pass"&&
            !array(&proof["observed"])?.is_empty(),"missing built case evidence {name}");
        evidence.insert(name,json!([digest(&result)?,digest(&observed)?]));
    }
    Ok(json!(evidence))
}
fn summary(run:&str,start:&V,source:&V)->V{
    json!({"subject":SUBJECT,"run":run,"startedAt":start,"result":"pass","exitCode":0,"source":source,"platform":source["target"],
        "command":["xmake","ws","consumers-built"],"build":{"target":source["target"]},"checks":checks(),"skipped":[],
        "counts":{"expected":7,"executed":7,"passed":7,"failed":0,"skipped":0}})
}
pub fn finish(ctx:&Context,spec:&V)->Result<V>{
    let run=string(&spec["run"])?;history::stamp(run)?;
    let mut row=summary(run,&spec["startedAt"],&spec["fingerprint"]);
    let closure=(||->Result<V>{
        require!(spec["error"].is_null(),"{}",spec["error"]);
        let completed=array(&spec["checks"])?;
        require!(completed.len()==7&&completed.iter().zip(checks()).all(|(v,id)|v["id"]==id && v["result"]=="pass"&&v["file"]==format!("cases/{id}.json")),"incomplete run");
        require!(history::latest(&ctx.data,SUBJECT)?==run,"newer or ambiguous built attempt");
        verify(&row,&fingerprint(ctx)?)?;
        attest(ctx,run)
    })();
    match closure{
        Ok(proofs)=>row["evidence"]=proofs,
        Err(e)=>{
            let mut passed=Vec::new();let mut skipped=Vec::new();let mut failed=0;
            for name in checks(){
                let parent=ctx.data.join("testing").join(SUBJECT).join(run).join(name);
                let result=parent.join("result.json");
                let observed=ordinary(&result).and_then(|_|read(&result)).ok();
                if observed.as_ref().is_some_and(|r|r["id"]==name&&r["result"]=="pass"){passed.push(name);}
                else if parent.join("started.json").exists(){failed+=1;}
                else{skipped.push(name);}
            }
            row["error"]=json!(e.to_string());row["result"]=json!("fail");row["exitCode"]=json!(1);
            row["checks"]=json!(passed);row["skipped"]=json!(skipped);
            row["counts"]=json!({"expected":7,"executed":passed.len()+failed,"passed":passed.len(),"failed":failed,"skipped":skipped.len()});
        }
    }
    history::save(&ctx.data,row)
}
pub fn audit(ctx:&Context)->Result<V>{
    let (path,row,hash)=latest(&ctx.data,SUBJECT)?;
    verify(&row,&fingerprint(ctx)?)?;
    let run=string(&row["run"])?;
    require!(row["evidence"]==attest(ctx,run)?&&digest(&path)?==hash&&history::latest(&ctx.data,SUBJECT)?==run,"built proof changed");
    Ok(json!({"run":run,"checks":checks(),"receipt":hash}))
}
fn matrix(ctx:&Context)->Result<()>{
    let subject="workspace/addons";
    let (path,row,original)=latest(&ctx.data,subject)?;
    let children=array(&row["children"])?;
    let count=children.len() as u64;
    require!(count>0&&["selected","passed","executed","expected"].iter().all(|&key|row["counts"][key].as_u64()==Some(count))
        &&row["counts"]["failed"]==0&&row["counts"]["blocked"]==0,"incomplete addon matrix");
    let mut seen=BTreeSet::new();
    for child in children{
        let id=string(&child["addon"])?;
        let language=id.strip_prefix("movement-").ok_or("foreign addon")?;
        require!(seen.insert(id)&&child["result"]=="pass","incomplete or repeated guest");
        let proof=guest(ctx,&built::product_for(ctx,language)?)?;
        require!(proof["run"]==row["run"]&&proof["subject"]==child["subject"]&&proof["command"]==row["command"],
            "changed guest attempt {id}");
    }
    if row["command"][2]=="check"||row["command"][2]=="check-addon" {
        let (_,worker,_)=latest(&ctx.data,"game/runtime/addon-worker/build")?;
        require!(worker["run"]==row["run"],"worker attempt changed");
        current_inputs(ctx,&worker)?;
    }
    require!(digest(&path)?==original&&history::latest(&ctx.data,subject)?==string(&row["run"])?,"matrix changed");
    Ok(())
}
pub fn stale(ctx:&Context)->Result<V>{
    let mut state=BTreeMap::new();
    for subject in array(&ctx.inventory["Subjects"])?.iter().filter(|r|r["State"]=="current").map(|r|string(&r["Id"])){
        let name=subject?;
        if !["validation","testing","logs"].iter().any(|tree|ctx.data.join(tree).join(name).exists()){continue}
        let result=match name{
            SUBJECT=>audit(ctx).map(|_|()),
            "workspace/addons"=>matrix(ctx),
            _=>latest(&ctx.data,name).and_then(|(file,row,hash)|{
                current_inputs(ctx,&row)?;
                require!(digest(&file)?==hash&&history::latest(&ctx.data,name)?==string(&row["run"])?,"attempt changed");
                Ok(())
            })
        };
        state.insert(name,result.err().map(|e|format!("stale: {e}")).unwrap_or_else(||"current".into()));
    }
    for package in array(&ctx.inventory["Packages"])?.iter().filter(|p|p["State"]=="current"){
        let name=string(&package["Path"])?;
        let result=built::product_for(ctx,string(&package["Language"])?).and_then(|p|guest(ctx,&p));
        state.insert(name,result.err().map(|e|format!("stale: {e}")).unwrap_or_else(||"current".into()));
    }
    Ok(json!(state))
}
pub fn controls(ctx:&Context,id:&str,spec:&V)->Result<V>{
    require!(spec["check"]=="exports-built","wrong control check");
    let run="2025-12-27_12-00-00_02-a";
    let dir=ctx.work.join("validation").join(SUBJECT).join(run);
    let source=json!({"target":"fixture","reference":"known","game/main.rs":"unchanged"});
    let mut row=summary(run,&json!("2025-12-27T12:00:00Z"),&source);
    row["finishedAt"]=json!("2025-12-27T12:00:01Z");
    let path=dir.join("result.json");
    publish(&path,&row)?;
    verify(&latest(&ctx.work,SUBJECT)?.1,&source)?;
    match id{
        "result-name"=>{
            let wrong=dir.join(string(&spec["file"])?);
            require!(wrong.parent()==Some(dir.as_path()),"unexpected fixture directory");publish(&wrong,&row)?;
            require!(read_result(&wrong,SUBJECT,run).is_err(),"wrong filename accepted");
        },
        "result-current"=>{
            outputs::controls(ctx,spec)?;
            for key in ["validationSlot","validationJob"] {
                let mut foreign=row.clone();
                foreign[key]=json!("foreign");
                require!(history::owner(&foreign).is_err(),"primary receipt accepted {key}");
            }
            for subject in ["workspace/build","workspace/test","workspace/test-server/focused","game/runtime/addon-worker/build",
                "workspace/test-worker","workspace/test-world","workspace/test-server-ungrouped"]{
                require!(workspace_roots(&json!({"subject":subject,"inputPaths":["Cargo.toml"]}),"windows").is_err(),
                    "incomplete source inventory accepted for {subject}");
            }
            let mut package=json!({"command":["xmake","ws","package"],"counts":{"fixtures":0,"passed":0}});
            worker_evidence(ctx,&package,"fixture")?;
            package["workerSha256"]=json!(sha(b"foreign"));
            require!(worker_evidence(ctx,&package,"fixture").is_err(),"build-only receipt claimed a worker");
            for key in ["reference",string(&spec["changed"])?]{
                let mut changed=source.clone();changed[key]=json!("changed");
                require!(verify(&row,&changed).is_err(),"stale {key} accepted");
            }
            row["checks"][1]=spec["wrong"].clone();
            require!(verify(&row,&source).is_err(),"missing named check accepted");
        },
        "failed-receipt"=>{
            for item in array(&spec["invalid"])?{
                let mut changed=row.clone();
                match string(item)?{
                    "failed"=>changed["result"]=json!("fail"),
                    "mismatched"=>changed["subject"]=json!("workspace/test"),
                    "typed"=>changed["exitCode"]=json!("0"),
                    "unreadable"=>{fs::write(&path,"{")?;require!(latest(&ctx.work,SUBJECT).is_err(),"bad JSON accepted");continue},
                    "missing"=>{changed["counts"]["passed"]=V::Null;require!(verify(&changed,&source).is_err(),"invalid counts");continue},
                    "newer"|"ambiguous"=>{
                        publish(&path,&row)?;
                        let mirror=ctx.work.join("logs").join(SUBJECT).join(if item=="newer"{"2025-12-27_12-00-00_03-a"}else{"2025-12-27_12-00-00-b"});
                        directory(&mirror)?;
                        if item=="newer"{require!(latest(&ctx.work,SUBJECT).is_err(),"older pass reused");}
                        else{require!(history::latest(&ctx.work,SUBJECT).is_err(),"mixed labels accepted");}
                        continue
                    },
                    _=>return Err("unknown receipt fault".into())
                }
                publish(&path,&changed)?;
                require!(read_result(&path,SUBJECT,run).is_err(),"bad receipt accepted {item}");
            }
            let catalog=read(ctx.root.join(consumers::CATALOG))?;
            for (args,want) in [(json!(["xmake","ws","check","--language=c,rust"]),true),(json!(["xmake","ws","check","--language=c"]),false),
                (json!(["xmake","ws","check-addon","movement-rust"]),true),(json!(["xmake","ws","check-addon","movement-c"]),false),
                (json!(["xmake","ws","check","--language=rust","--unknown"]),false)]{
                require!(selection(&args,"rust",&catalog).is_ok()==want,"wrong selector accepted");
            }
        },
        _=>return Err("unknown receipt control".into())
    }
    Ok(json!({"control":id,"run":run}))
}
