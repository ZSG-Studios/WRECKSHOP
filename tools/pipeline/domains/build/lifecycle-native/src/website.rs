use super::*;
use std::{collections::BTreeMap, process::Command};

const SOURCES: &[&str] = &["website/package.json","website/package-lock.json","website/astro.config.mjs",
    "website/src","documents/index.md","documents/guides","tools/pipeline/domains/build/website.lua","tools/pipeline/domains/build/lifecycle_bridge.lua",
    "tools/pipeline/domains/build/lifecycle-native/src","tools/pipeline/domains/build/lifecycle-native/Cargo.toml",
    "tools/pipeline/domains/build/lifecycle-native/Cargo.lock",
    "tools/tests/suites/build-website/suite.json"];

fn collect(root: &Path, path: &Path, out: &mut BTreeMap<String,String>) -> Result<()> {
    let meta = plain(path)?;
    if meta.is_dir() {
        for e in fs::read_dir(path)? { collect(root,&e?.path(),out)?; }
    } else {
        let key = path.strip_prefix(root)?.to_str().ok_or("invalid website source path")?.replace('\\',"/");
        out.insert(key,hash(path)?);
    }
    Ok(())
}

fn snapshot(root: &Path, source: &Value) -> Result<(Vec<String>,BTreeMap<String,String>)> {
    let host = field(source,"host")?;
    require(matches!(host,"windows"|"linux"|"macos"), "unrecognized website backend")?;
    let mut paths: Vec<String> = SOURCES.iter().map(|s|s.to_string()).collect();
    let mut hashes = BTreeMap::new();
    for (name,key) in [("rust","rustPinSha256"),("packages","toolPinsSha256")] {
        let mut file = format!("tools/pipeline/backends/{host}/{name}.json");
        if host != "windows" && !exists(&root.join(&file))? {
            file = format!("tools/pipeline/backends/{host}/toolchain.json");
        }
        let actual = hash(&root.join(&file))?;
        require(actual == field(source,key)?, "website backend pin changed")?;
        if !paths.contains(&file) { paths.push(file.clone()); }
        hashes.insert(file,actual);
    }
    for name in SOURCES { collect(root,&root.join(name), &mut hashes)?; }
    Ok((paths,hashes))
}

fn distribution(root: &Path, testing: &Path, logs: &Path, request: &Value, record: &mut Value) -> Result<()> {
    let lock = root.join("website/package-lock.json");
    require(exists(&lock)?, "missing website/package-lock.json")?;
    let (paths,inputs) = snapshot(root,&request["source"])?;
    record["inputPaths"] = json!(paths);
    record["inputs"] = json!(inputs);
    record["lockSha256"] = json!(inputs["website/package-lock.json"]);
    let stage = testing.join("website");
    fresh(&stage)?;
    require(!exists(&testing.join("dist"))?, "website output already exists")?;
    for (source, expected) in &inputs {
        if !(source.starts_with("website/") || source.starts_with("documents/")) { continue; }
        let file = testing.join(source);
        mkdir(file.parent().ok_or("missing staged parent")?)?;
        fs::copy(root.join(source), &file)?;
        require(hash(&file)? == *expected,"website source changed while staging")?;
    }
    let node = Path::new(field(request,"node")?);
    let npm = Path::new(field(request,"npm")?);
    record["build"]["nodeSha256"] = json!(hash(node)?);
    record["build"]["npmSha256"] = json!(hash(npm)?);
    let cache = Path::new(field(request,"data")?).join("cache/npm");
    mkdir(&cache)?;
    let mut install = Command::new(node);
    install.arg(npm).args(["ci","--ignore-scripts","--no-fund","--no-audit","--cache"]).arg(cache);
    if request["offline"] == true { install.arg("--offline"); }
    let execute = |command: &mut Command, log: &str, record: &mut Value| -> Result<()> {
        let file = fs::File::create_new(logs.join(log))?;
        let status = command.current_dir(&stage).env("ASTRO_TELEMETRY_DISABLED","1")
            .stdout(file.try_clone()?).stderr(file).status()?;
        if !status.success() {
            record["exitCode"] = json!(status.code().unwrap_or(1));
            return Err(format!("website command failed, see {}",logs.join(log).display()).into());
        }
        Ok(())
    };
    execute(&mut install,"install.log",record)?;
    let astro = load(&stage.join("node_modules/astro/package.json"))?;
    let version = field(&astro,"version")?;
    require(load(&stage.join("package-lock.json"))?["packages"]["node_modules/astro"]["version"] == version,
        "installed Astro differs from the lockfile")?;
    let bin = astro["bin"].as_str().or(astro["bin"]["astro"].as_str()).ok_or("missing Astro entry")?;
    require(!Path::new(bin).is_absolute() && !bin.contains("..") && !bin.contains('\\') && !bin.contains(':'),
        "invalid Astro package entry")?;
    let script = stage.join("node_modules/astro").join(bin);
    ordinary(&script,true)?;
    record["build"]["compiler"] = json!(format!("Astro {version}"));
    execute(Command::new(node).arg(script).arg("build"),"build.log",record)?;
    require(snapshot(root,&request["source"])? == (paths,inputs), "website inputs changed during build")?;
    require(record["build"]["nodeSha256"] == hash(node)? && record["build"]["npmSha256"] == hash(npm)?,
        "website tool changed during build")?;
    let dist = testing.join("dist");
    ordinary(&dist,false)?;
    let mut artifacts = BTreeMap::new();
    collect(&dist,&dist,&mut artifacts)?;
    let pages: Vec<_> = artifacts.keys().filter(|s| s.as_str()=="index.html" || s.ends_with("/index.html")).collect();
    record["pages"] = json!(pages);
    let folder = dist.strip_prefix(root)?.to_str().ok_or("invalid distribution path")?.replace('\\',"/");
    record["outputPaths"] = json!([folder]);
    record["outputs"] = json!(artifacts.iter().map(|(file,sha)| (format!("{folder}/{file}"),sha)).collect::<BTreeMap<_,_>>());
    record["build"]["artifacts"] = json!(artifacts);
    record["required"] = json!(["compiler","nodeSha256","npmSha256","artifacts"]);
    record["dist"] = json!(dist);
    Ok(())
}

fn check(dist: &Path, id: &str) -> Result<Value> {
    let name = match id {
        "homepage" => "index.html",
        "rust-guide" => "guides/check-an-addon/index.html",
        "search-index" => "pagefind/pagefind.js",
        _ => return Err("unknown website output check".into())
    };
    let file = dist.join(name);
    ordinary(&file,true)?;
    require(fs::metadata(&file)?.len()>0,"empty website output")?;
    if id == "rust-guide" {
        require(fs::read_to_string(&file)?.contains("movement-rust"),"missing Rust guide movement-rust content")?;
    }
    Ok(json!({"result":"pass","id":id,"file":name,"sha256":hash(&file)?}))
}

fn attempt(root: &Path, request: &Value, data: &Path, run: &str, all: bool) -> Result<Value> {
    let testing = data.join("testing/website/build").join(run);
    let logs = data.join("logs/website/build").join(run);
    let validation = data.join("validation/website/build").join(run);
    fresh(&validation)?;
    let mut record = json!({"subject":"website/build","run":run,"startedAt":request["startedAt"],
        "command":request["command"],"platform":request["target"],"target":request["target"],"source":request["source"],"result":"interrupted",
        "exitCode":null,"logs":[],"build":{"role":"static website","linker":"missing: no native linking"}});
    let clock = Instant::now();
    let outcome = (|| -> Result<()> {
        fresh(&logs)?;
        distribution(root,&testing,&logs,request,&mut record)?;
        if all {
            let dist = Path::new(field(&record,"dist")?);
            let mut checks = vec![];
            for id in ["homepage","rust-guide","search-index"] {
                let observed = check(dist,id)?;
                require(record["build"]["artifacts"][field(&observed,"file")?] == observed["sha256"],"site artifact changed")?;
                checks.push(id);
            }
            record["checks"] = json!(checks);
        }
        Ok(())
    })();
    record["durationSeconds"] = json!(clock.elapsed().as_secs_f64());
    record["logs"] = json!(["install.log","build.log"].into_iter().filter(|f| logs.join(f).is_file()).collect::<Vec<_>>());
    if let Err(error) = &outcome {
        record["result"] = json!("fail");
        if record["exitCode"].is_null() { record["exitCode"] = json!(1); }
        record["error"] = json!(error.to_string());
    } else {
        record["exitCode"] = json!(0);
        record["result"] = json!("pass");
    }
    record["finishedAt"] = json!(timestamp());
    publish(&validation.join("result.json"),&record)?;
    outcome?;
    Ok(record)
}

fn timestamp() -> String {
    let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap_or_default();
    let seconds = now.as_secs();
    let (mut year, mut day) = (1970u64,seconds/86400);
    let leap = |y:u64| y%4 == 0 && (y%100 != 0 || y%400 == 0);
    loop {
        let days = if leap(year) {366} else {365};
        if day < days { break; }
        year += 1; day -= days;
    }
    let mut month = 1;
    for length in [31,if leap(year) {29} else {28},31,30,31,30,31,31,30,31,30,31] {
        if day < length { break; }
        day -= length; month += 1;
    }
    format!("{year:04}-{month:02}-{:02}T{:02}:{:02}:{:02}.{:06}Z",
        day+1,(seconds/3600)%24,(seconds/60)%60,seconds%60,now.subsec_micros())
}

pub fn run(root: &Path, spec: &Value) -> Result<Value> {
    let id = field(spec,"id")?;
    if id == "missing-lock-receipt" {
        let dir = scratch(root,spec)?.join("site [empty]");
        mkdir(&dir.join("website"))?;
        let data = dir.join(".data");
        require(attempt(&dir,spec,&data,"missing-lock",false).is_err(),"missing website lock accepted")?;
        let receipt = load(&data.join("validation/website/build/missing-lock/result.json"))?;
        require(receipt["result"]=="fail" && receipt["exitCode"]==1 &&
            field(&receipt,"error")?.contains("package-lock.json") && !exists(&data.join("testing"))?,
            "missing or incorrect website failure receipt")?;
        return Ok(json!({"id":id,"result":"pass","evidence":dir}));
    }
    if id == "build" {
        let production = spec["production"] == true;
        let data = if production { PathBuf::from(field(spec,"data")?) } else { scratch(root,spec)? };
        require(data.starts_with(root.join(".data")) && !data.components().any(|p| p == std::path::Component::ParentDir),
            "website output outside workspace")?;
        let mut request = spec.clone();
        let run = if production {
            let claim = &spec["claim"];
            let name = field(claim,"run")?;
            require(regex::Regex::new(r"^\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d(?:_\d{2,})?(?:-[a-z0-9-]+)?$")?.is_match(name),
                "invalid website run name")?;
            ordinary(&data.join("tmp/run-claims").join(name),true)?;
            request["startedAt"] = json!(field(claim,"startedAt")?);
            name
        } else {
            request["startedAt"] = json!(timestamp());
            "isolated-site"
        };
        let record = attempt(root,&request,&data,run,production)?;
        let receipt = load(&data.join("validation/website/build").join(run).join("result.json"))?;
        require(receipt["source"]["rustPinSha256"]==request["source"]["rustPinSha256"] &&
            receipt["source"]["toolPinsSha256"]==request["source"]["toolPinsSha256"] &&
            receipt["outputs"]==record["outputs"] && receipt["outputPaths"]==record["outputPaths"] &&
            receipt["build"]["artifacts"]==record["build"]["artifacts"], "website receipt differs from staged build")?;
        return Ok(json!({"id":id,"result":"pass","run":run,"dist":record["dist"],"artifacts":record["build"]["artifacts"]}));
    }
    let dist = Path::new(field(spec,"dist")?);
    let observed = check(dist,id)?;
    require(observed["file"] == spec["file"] && observed["sha256"] == spec["sha256"], "changed website artifact")?;
    if id == "homepage" {
        let sample = scratch(root,spec)?;
        fresh(&sample.join("site [ab]"))?;
        fresh(&sample.join("site a"))?;
        fs::write(sample.join("site [ab]/index.html"),"fixture")?;
        check(&sample.join("site [ab]"), "homepage")?;
    }
    Ok(observed)
}
