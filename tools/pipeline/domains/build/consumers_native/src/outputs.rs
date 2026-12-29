//! Validate the actual images named by workspace and website producers.
use super::*;

pub(super) fn native_root(ctx:&Context)->Result<PathBuf>{
    let output=Path::new(string(&ctx.request["output"])?);
    let relative=output.strip_prefix(&ctx.data)?;
    require!(!relative.as_os_str().is_empty()&&relative.components().all(|c|matches!(c,std::path::Component::Normal(_))),
        "native output is outside the active data root");
    ordinary(output)?;
    Ok(output.to_owned())
}

const PROJECT:&str="tools/pipeline/domains/daybreak/native";
const CONSUMER:&str="game/shared/networking/connection/private_process.rs";
const WINDOWS_SOURCE:&str="game/shared/networking/connection/private_windows.rs";
const UNIX_SOURCE:&str="game/shared/networking/connection/private_unix.rs";
const PACKAGER:&str="tools/pipeline/domains/build/private_files.lua";
const CARGO:&str="tools/pipeline/domains/build/cargo.lua";

// Match private_files.lua identity() and files.lua fingerprint(). The inputs
// are checked against the checkout before the receipt reaches this point.
pub(super) fn private_helper(ctx:&Context,row:&V,dir:&Path)->Result<()> {
    require!(slot::primary()&&ctx.data==ctx.root.join(".data")&&dir.starts_with(&ctx.data),"private helper requires primary evidence");
    verify_image(ctx,row,dir)
}

fn verify_image(ctx:&Context,row:&V,dir:&Path)->Result<()> {
    let helper=&row["build"]["privateHelper"];
    let suffix=string(&ctx.request["suffix"])?;
    let target=string(&ctx.request["target"])?;
    let host=string(&ctx.request["host"])?;
    require!(matches!(host,"windows"|"linux"|"macos") && suffix==if host=="windows"{".exe"}else{""},
        "invalid helper platform");
    let file=format!("wreckshop-private-files{suffix}");
    require!(helper["file"]==file && helper["target"]==target && row["build"]["target"]==target,
        "wrong private helper name or target");
    let backend=format!("tools/pipeline/backends/{host}/build.lua");
    let mut files=BTreeSet::new();
    for input in [PROJECT,CONSUMER,WINDOWS_SOURCE,UNIX_SOURCE,".cargo",PACKAGER,CARGO,backend.as_str()]{
        expand(&ctx.root,&ctx.root.join(input),&mut files)?;
    }
    let manifest=format!("{PROJECT}/Cargo.toml");
    let lock=format!("{PROJECT}/Cargo.lock");
    let inputs=&row["inputs"];
    require!(files.contains(&manifest)&&files.contains(&lock)&&files.contains(&format!("{PROJECT}/src/main.rs"))&&
        helper["manifestSha256"]==inputs[manifest.as_str()]&&helper["lockSha256"]==inputs[lock.as_str()],
        "missing or changed private helper project");
    let mut lines=Vec::new();
    for key in files {
        let expected=string(&inputs[key.as_str()])?;
        if !slot::primary(){
            require!(single_hash(&ctx.root.join(&key))?==expected,"selected helper source changed: {key}");
        }
        lines.push(format!("{expected}  {key}"));
    }
    require!(helper["inputsSha256"]==sha(lines.join("\n")),"private helper source fingerprint changed");
    for (name,key) in [("rustc","compilerSha256"),("linker","linkerSha256")]{
        let path=Path::new(string(&ctx.request[name])?);
        let actual=if slot::primary(){digest(path)?}else{single_hash(path)?};
        require!(helper[key]==actual,"private helper {name} changed");
    }
    let path=dir.join(&file);
    let mut image=private_file(&path)?;
    let meta=image.metadata()?;
    require!(meta.len()>0,"empty private helper {}",path.display());
    #[cfg(unix)] {
        use std::os::unix::fs::PermissionsExt;
        require!(meta.permissions().mode()&0o111!=0,"private helper is not executable");
    }
    let mut hash=Sha256::new();
    std::io::copy(&mut image,&mut hash)?;
    require!(helper["sha256"]==format!("{:X}",hash.finalize()),"changed private helper {}",path.display());
    Ok(())
}

fn cargo_images(ctx:&Context,run:&str)->Result<BTreeMap<String,PathBuf>> {
    let file=ctx.data.join("logs/workspace/test").join(run).join("cargo.stderr");
    ordinary(&file)?;
    let mut images=BTreeMap::new();
    let running=Regex::new(r"^\s*Running .*?\((.+)\)\s*$")?;
    for line in fs::read_to_string(file)?.lines(){
        if let Some(captures)=running.captures(line){
            let image=ctx.root.join(&captures[1]);
            let name=image.file_name().and_then(|v|v.to_str()).ok_or("invalid Cargo image name")?;
            require!(images.insert(name.to_owned(),image).is_none(),"duplicate Cargo image");
        }
    }
    Ok(images)
}

fn server_images(ctx:&Context,row:&V)->Result<BTreeMap<String,PathBuf>> {
    let focused=&row["focused"];
    let mut filters=BTreeSet::new();
    let mut ordered=Vec::new();
    let selectors=array(&focused["selectors"])?;
    let group=string(&row["subject"])?.strip_prefix("workspace/test-server/").ok_or("wrong server subject")?;
    require!(!selectors.is_empty() && focused["groups"].as_object().is_some_and(|g|g.len()==selectors.len())
        && (group=="focused"||selectors.len()==1&&selectors[0]==group),"wrong server groups");
    for selector in selectors {
        let cases=array(&focused["groups"][string(selector)?])?;
        require!(!cases.is_empty(),"empty server group");
        for value in cases{
            let filter=string(value)?;
            require!(filters.insert(filter),"repeated server filter");
            ordered.push(filter);
        }
    }
    let count=ordered.len() as u64;
    require!(count>0 && focused["selected"]==count && row["counts"]["passed"]==count &&
        row["counts"]["selected"]==count && focused["outputExceeded"]==false &&
        focused["caseSha256"]==sha(ordered.join("\n")),"incomplete server selection");
    let cases=ctx.root.join("tools/tests/suites/native-rust-server/cases");
    let work=ctx.data.join("testing").join(string(&row["subject"])?).join(string(&row["run"])?).join("rust-server");
    let mut images=BTreeMap::new();
    for (id,hash) in row["build"]["artifacts"].as_object().ok_or("no server artifacts")? {
        safe(id)?;
        require!(!id.contains('/'),"not a server case id");
        let file=cases.join(format!("{id}.json"));
        let result=work.join(id).join("result.json");
        ordinary(&file)?;
        ordinary(&result)?;
        let case=read(file)?;
        let retained=read(result)?;
        require!(case["id"]==*id && retained["id"]==*id && retained["result"]=="pass" &&
            retained["source"]==case["source"] && retained["filter"]==case["filter"] &&
            filters.remove(string(&case["filter"])?) && retained["harness_sha256"]==*hash,"mismatched server evidence {id}");
        images.insert(id.clone(),PathBuf::from(string(&retained["harness"])?));
    }
    require!(filters.is_empty()&&images.values().collect::<BTreeSet<_>>().len()==1,"incomplete or mixed server harnesses");
    Ok(images)
}

pub(super) fn harnesses(ctx:&Context,row:&V)->Result<()> {
    let output=harness_directory(ctx,row)?;
    private_helper(ctx,row,&output)
}

fn harness_directory(ctx:&Context,row:&V)->Result<PathBuf> {
    let hashes=row["build"]["artifacts"].as_object().ok_or("no test artifacts")?;
    let paths=row["build"]["artifactPaths"].as_object().ok_or("no test artifact paths")?;
    require!(!hashes.is_empty() && hashes.len()==paths.len(),"incomplete test artifact map");
    let run=string(&row["run"])?;
    let (images,output,log)=if row["subject"]=="workspace/test" {
        (cargo_images(ctx,run)?,native_root(ctx)?.join("debug/deps"),ctx.data.join("logs/workspace/test").join(run))
    } else {
        let target=string(&ctx.request["target"])?;
        safe(target)?;
        (server_images(ctx,row)?,ctx.data.join("build/native-tests").join(target).join("server").join(target).join("debug/deps"),
            ctx.data.join("testing").join(string(&row["subject"])?).join(run).join("native-logs/rust-server"))
    };
    let retained:V=serde_json::from_reader(private_file(&log.join("private-files.json"))?)?;
    require!(retained==row["build"]["privateHelper"],"inconsistent private helper evidence");
    require!(output.starts_with(&ctx.data)&&images.len()==hashes.len(),"missing or extra harnesses");
    // Cargo may hard-link its images. Check the bytes once per shared server executable.
    let mut verified=BTreeMap::new();
    for (id,expected) in hashes {
        let relative=string(paths.get(id).ok_or("missing test artifact path")?)?;
        safe(relative)?;
        let file=ctx.data.join(relative);
        require!(file.parent()==Some(output.as_path()) && images.get(id)==Some(&file) &&
            relative.ends_with(string(&ctx.request["suffix"])?),"wrong executable path {id}");
        if !verified.contains_key(relative) {
            let actual=digest(&file)?;
            let meta=fs::metadata(&file)?;
            require!(meta.is_file()&&meta.len()>0,"empty executable {id}");
            #[cfg(unix)] {
                use std::os::unix::fs::PermissionsExt;
                require!(meta.permissions().mode()&0o111!=0,"test image is not executable {id}");
            }
            verified.insert(relative,actual);
        }
        require!(verified[relative]==string(expected)?,"stale executable {id}");
    }
    // Every image above must share the producer's exact debug/deps folder.
    Ok(output)
}

// Only the selected receipt writer calls this after authenticating the scope,
// reader and step. No primary product or user-selected directory is eligible.
pub(super) fn selected_images(ctx:&Context,row:&V)->Result<()> {
    require!(!slot::primary()&&native_root(ctx)?==ctx.data.join("build"),"wrong selected build directory");
    let dir=ctx.data.join("build/debug");
    match string(&row["subject"])? {
        "workspace/build"=>{
            let compiled=ctx.data.join("build/pipeline/private-files/windows/x86_64")
                .join(string(&ctx.request["target"])?).join("debug/wreckshop-private-files.exe");
            require!(row["build"]["privateHelper"]["sha256"]==digest(&compiled)?,"different selected Cargo helper");
            let prior_test=dir.join("deps/wreckshop-private-files.exe");
            match fs::symlink_metadata(&prior_test) {
                Ok(_)=>require!(row["build"]["privateHelper"]["sha256"]==single_hash(&prior_test)?,
                    "changed private helper from an earlier selected test"),
                Err(e) if e.kind()==std::io::ErrorKind::NotFound=>{},
                Err(e)=>return Err(e.into())
            }
            let artifacts=row["build"]["artifacts"].as_object().ok_or("no selected build outputs")?;
            require!(artifacts.len()==3,"wrong selected build product count");
            for name in ["wreckshop","wreckshop-worker","wreckshop-dotnet-pack"] {
                let product=dir.join(format!("{name}.exe"));
                require!(artifacts.get(name).and_then(V::as_str)==Some(digest(&product)?.as_str())
                    &&fs::metadata(&product)?.len()>0,"wrong selected build product {name}");
            }
            verify_image(ctx,row,&dir)
        },
        "workspace/test"=>{
            let deps=harness_directory(ctx,row)?;
            require!(deps==dir.join("deps"),"wrong selected harness directory");
            verify_image(ctx,row,&deps)
        },
        _=>Err("unexpected selected workspace receipt".into())
    }
}

pub(super) fn single_hash(file:&Path)->Result<String>{
    let mut input=private_file(file)?;
    let mut hash=Sha256::new();
    std::io::copy(&mut input,&mut hash)?;
    Ok(format!("{:X}",hash.finalize()))
}

fn distribution(root:&Path,dist:&Path,row:&V)->Result<()> {
    let folder=dist.strip_prefix(root)?.to_str().ok_or("invalid website folder")?.replace('\\',"/");
    require!(Path::new(string(&row["dist"])?)==dist && row["outputPaths"]==json!([folder]),"wrong website output root");
    let mut files=BTreeSet::new();
    expand(dist,dist,&mut files)?;
    let artifacts=row["build"]["artifacts"].as_object().ok_or("missing website artifacts")?;
    let outputs=row["outputs"].as_object().ok_or("missing website output inventory")?;
    require!(artifacts.len()==files.len()&&outputs.len()==files.len(),"website output membership changed");
    let mut pages=Vec::new();
    for name in &files {
        safe(name)?;
        let file=dist.join(name);
        let actual=single_hash(&file)?;
        require!(artifacts.get(name).and_then(V::as_str)==Some(actual.as_str()) &&
            outputs.get(&format!("{folder}/{name}")).and_then(V::as_str)==Some(actual.as_str()),"stale website artifact {name}");
        if name=="index.html"||name.ends_with("/index.html"){pages.push(name);}
    }
    require!(row["pages"]==json!(pages),"website page list changed");
    let guide="guides/check-an-addon/index.html";
    for name in ["index.html",guide,"pagefind/pagefind.js"] {
        require!(files.contains(name)&&fs::metadata(dist.join(name))?.len()>0,"missing required output {name}");
    }
    require!(fs::read_to_string(dist.join(guide))?.contains("movement-rust"),"missing Rust guide");
    Ok(())
}

pub(super) fn website(ctx:&Context,row:&V)->Result<()> {
    let host=string(&ctx.request["host"])?;
    let target=string(&ctx.request["target"])?;
    let source=&row["source"];
    let build=&row["build"];
    if let Some(message)=ctx.request["website_error"].as_str(){
        return Err(format!("website Node inventory unavailable: {message}").into());
    }
    require!(source["host"]==host && row["target"]==target && row["command"][2]=="website" &&
        row["checks"]==json!(["homepage","rust-guide","search-index"]) &&
        row["logs"]==json!(["install.log","build.log"]),"wrong website build or checks");
    let mut inputs=vec!["website/package.json","website/package-lock.json","website/astro.config.mjs",
        "website/src","documents","tools/pipeline/domains/build/website.lua","tools/pipeline/domains/build/lifecycle_bridge.lua",
        "tools/pipeline/domains/build/lifecycle-native/src","tools/pipeline/domains/build/lifecycle-native/Cargo.toml",
        "tools/pipeline/domains/build/lifecycle-native/Cargo.lock","tools/tests/suites/build-website/suite.json"]
        .into_iter().map(str::to_owned).collect::<Vec<_>>();
    for pin in ["rust","packages"]{
        let name=pin_path(ctx,pin)?.strip_prefix(&ctx.root)?.to_str().ok_or("wrong pin path")?.replace('\\',"/");
        if !inputs.contains(&name){inputs.push(name);}
    }
    require!(row["inputPaths"]==json!(inputs) && row["lockSha256"]==row["inputs"]["website/package-lock.json"],
        "website source inventory or lock changed");
    let lock=read(ctx.root.join("website/package-lock.json"))?;
    let version=string(&lock["packages"]["node_modules/astro"]["version"])?;
    let tool=&ctx.request["website"];
    let folder=Path::new(string(&ctx.request["paths"]["node"])?);
    let probe=string(&tool["probe"])?;
    safe(probe)?;
    let npm=if host=="windows"{"node_modules/npm/bin/npm-cli.js"}else{"lib/node_modules/npm/bin/npm-cli.js"};
    require!(build["compiler"]==format!("Astro {version}") && string(&source["node"])?==string(&tool["node"])? &&
        build["nodeSha256"]==single_hash(&folder.join(probe))? && build["npmSha256"]==single_hash(&folder.join(npm))?,
        "website compiler or Node tools changed");
    let backend=ctx.root.join("tools/pipeline/backends").join(host).join("build.lua");
    let helper=ctx.data.join("build/verification/lifecycle").join(target).join("debug")
        .join(format!("wreckshop-build-helper{}",string(&ctx.request["suffix"])?));
    require!(string(&source["backend"])?.eq_ignore_ascii_case(&digest(&backend)?) &&
        string(&source["helper"])?.eq_ignore_ascii_case(&digest(&helper)?),"website backend or helper changed");
    let dist=ctx.data.join("testing/website/build").join(string(&row["run"])?).join("dist");
    distribution(&ctx.root,&dist,row)
}

fn helper_fixture(ctx:&Context,test:&mut V)->Result<()> {
    // Isolated bytes, never executed. Bind each identity field independently.
    let mut input=BTreeMap::new();
    for key in [format!("{PROJECT}/Cargo.toml"),format!("{PROJECT}/Cargo.lock"),format!("{PROJECT}/src/main.rs"),
        ".cargo/config.toml".to_owned(),CONSUMER.to_owned(),WINDOWS_SOURCE.to_owned(),UNIX_SOURCE.to_owned(),
        PACKAGER.to_owned(),CARGO.to_owned(),
        "tools/pipeline/backends/windows/build.lua".to_owned()] {
        let file=ctx.root.join(&key);
        directory(file.parent().ok_or("no helper fixture parent")?)?;
        fs::File::create_new(file)?.write_all(key.as_bytes())?;
        input.insert(key.clone(),sha(&key));
    }
    let lines=input.iter().map(|(key,value)|format!("{value}  {key}")).collect::<Vec<_>>();
    for name in ["rustc","linker"] {
        fs::File::create_new(string(&ctx.request[name])?)?.write_all(name.as_bytes())?;
    }
    test["inputs"]=json!(input);
    test["build"]["target"]=json!("fixture");
    test["build"]["privateHelper"]=json!({"file":"wreckshop-private-files.exe","target":"fixture",
        "sha256":sha("fresh"),"inputsSha256":sha(lines.join("\n")),
        "manifestSha256":sha(format!("{PROJECT}/Cargo.toml")),"lockSha256":sha(format!("{PROJECT}/Cargo.lock")),
        "compilerSha256":sha("rustc"),"linkerSha256":sha("linker")});
    Ok(())
}

pub(super) fn controls(ctx:&Context,spec:&V)->Result<()> {
    let root=ctx.work.join("test [images]");
    let data=root.join(".data");
    let output=data.join("build");
    let name=string(&spec["harness"])?;
    safe(name)?;
    require!(!name.contains('/') && name.ends_with(".exe"),"invalid fixture executable name");
    let relative=format!("build/debug/deps/{name}");
    let image=data.join(&relative);
    let logs=data.join("logs/workspace/test/fixture");
    directory(&logs)?;
    directory(image.parent().ok_or("no fixture parent")?)?;
    fs::File::create_new(logs.join("cargo.stderr"))?.write_all(
        format!("    Running unittests src/lib.rs (.data/{relative})\n").as_bytes())?;
    let fixture=Context{root,data,work:ctx.work.clone(),inventory:V::Null,
        request:json!({"output":output,"suffix":".exe","target":"fixture","host":"windows",
            "rustc":output.join("rustc"),"linker":output.join("linker")})};
    let mut test=json!({"subject":"workspace/test","run":"fixture","build":{"artifacts":{},"artifactPaths":{}}});
    helper_fixture(&fixture,&mut test)?;
    slot::receipt_controls(&test["build"]["privateHelper"])?;
    publish(&logs.join("private-files.json"),&test["build"]["privateHelper"])?;
    test["build"]["artifacts"][name]=json!(sha("fresh"));
    test["build"]["artifactPaths"][name]=json!(relative);
    require!(harnesses(&fixture,&test).is_err(),"missing test image accepted");
    fs::File::create_new(&image)?.write_all(b"fresh")?;
    #[cfg(unix)] {
        use std::os::unix::fs::PermissionsExt;
        fs::set_permissions(&image,fs::Permissions::from_mode(0o700))?;
    }
    let sibling=image.with_file_name("wreckshop-private-files.exe");
    let product=output.join("debug/wreckshop-private-files.exe");
    fs::copy(&image,&product)?;
    private_helper(&fixture,&test,&output.join("debug"))?;
    require!(harnesses(&fixture,&test).is_err(),"helper in another directory accepted");
    fs::copy(&image,&sibling)?;
    harnesses(&fixture,&test)?;
    for key in ["file","target","manifestSha256","lockSha256","inputsSha256","compilerSha256","linkerSha256","sha256"] {
        let mut invalid=test.clone();
        invalid["build"]["privateHelper"][key]=V::Null;
        require!(private_helper(&fixture,&invalid,&output.join("debug")).is_err(),"missing helper field accepted {key}");
    }
    for key in [CONSUMER,WINDOWS_SOURCE,UNIX_SOURCE] {
        let mut invalid=test.clone();
        invalid["inputs"][key]=json!(sha("changed source"));
        require!(harnesses(&fixture,&invalid).is_err(),"stale helper import accepted {key}");
    }
    fs::write(&sibling,"changed")?;
    require!(harnesses(&fixture,&test).is_err(),"changed helper sibling accepted");
    fs::write(&sibling,"fresh")?;
    let mut invalid=test.clone();
    invalid["build"]["artifactPaths"]=json!({"other":relative});
    require!(harnesses(&fixture,&invalid).is_err(),"mismatched executable keys accepted");
    let other=output.join(name);
    fs::copy(&image,&other)?;
    invalid["build"]["artifactPaths"]=json!({});
    invalid["build"]["artifactPaths"][name]=json!(format!("build/{name}"));
    require!(harnesses(&fixture,&invalid).is_err(),"redirected executable accepted");
    fs::write(&image,"changed")?;
    require!(harnesses(&fixture,&test).is_err(),"changed executable accepted");

    let server="workspace/test-server/timing";
    let relative=format!("build/native-tests/fixture/server/fixture/debug/deps/{name}");
    let shared=fixture.data.join(&relative);
    directory(shared.parent().ok_or("no server fixture parent")?)?;
    fs::copy(&other,&shared)?;
    let mut batch=json!({"subject":server,"run":"fixture","build":{"artifacts":{},"artifactPaths":{}},
        "counts":{"selected":2,"passed":2},"focused":{"selectors":["timing"],"selected":2,
            "outputExceeded":false,"groups":{"timing":["first","second"]},"caseSha256":sha("first\nsecond")}});
    batch["inputs"]=test["inputs"].clone();
    batch["build"]["target"]=test["build"]["target"].clone();
    batch["build"]["privateHelper"]=test["build"]["privateHelper"].clone();
    let record=fixture.data.join("testing").join(server).join("fixture/native-logs/rust-server/private-files.json");
    publish(&record,&batch["build"]["privateHelper"])?;
    for id in ["first","second"]{
        let mut case=json!({"id":id,"filter":id,"source":"fixture.rs"});
        let source=fixture.root.join("tools/tests/suites/native-rust-server/cases").join(format!("{id}.json"));
        publish(&source,&case)?;
        case["result"]=json!("pass");
        case["harness"]=json!(shared);
        case["harness_sha256"]=json!(sha("fresh"));
        publish(&fixture.data.join("testing").join(server).join("fixture/rust-server").join(id).join("result.json"),&case)?;
        batch["build"]["artifacts"][id]=case["harness_sha256"].clone();
        batch["build"]["artifactPaths"][id]=json!(relative);
    }
    require!(harnesses(&fixture,&batch).is_err(),"server accepted the workspace helper location");
    fs::copy(&other,shared.with_file_name("wreckshop-private-files.exe"))?;
    harnesses(&fixture,&batch)?;
    batch["build"]["artifacts"]["second"]=json!(sha("different"));
    require!(harnesses(&fixture,&batch).is_err(),"mismatched shared server evidence accepted");
    batch["build"]["artifacts"]["second"]=json!(sha("fresh"));
    fs::write(&shared,"changed")?;
    require!(harnesses(&fixture,&batch).is_err(),"changed server executable accepted");

    let dist=fixture.root.join("dist");
    let mut site=json!({"dist":dist,"outputPaths":["dist"],"outputs":{},"build":{"artifacts":{}},
        "pages":["guides/check-an-addon/index.html","index.html"]});
    for name in ["index.html","guides/check-an-addon/index.html","pagefind/pagefind.js"] {
        let file=dist.join(name);
        directory(file.parent().ok_or("no site fixture parent")?)?;
        fs::File::create_new(&file)?.write_all(b"movement-rust")?;
        let hash=single_hash(&file)?;
        site["build"]["artifacts"][name]=json!(hash);
        site["outputs"][format!("dist/{name}")]=json!(hash);
    }
    distribution(&fixture.root,&dist,&site)?;
    let mut invalid=site.clone();
    invalid["outputs"]["dist/index.html"]=V::Null;
    require!(distribution(&fixture.root,&dist,&invalid).is_err(),"mismatched website output accepted");
    fs::write(dist.join("index.html"),"different")?;
    require!(distribution(&fixture.root,&dist,&site).is_err(),"changed website page accepted");
    Ok(())
}
