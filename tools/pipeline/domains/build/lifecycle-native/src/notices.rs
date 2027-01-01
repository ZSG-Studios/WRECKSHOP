use super::*;
use regex::Regex;
use std::{collections::{BTreeMap,BTreeSet},process::Command};

type Groups = BTreeMap<String,BTreeMap<String,String>>;
fn text(path: &Path) -> Result<String> {
    // Registry caches may share files across package stores. These inputs are read-only.
    Ok(fs::read_to_string(path)?.trim_start_matches('\u{feff}').replace("\r\n","\n"))
}

fn cached(home: &Path) -> Result<BTreeSet<String>> {
    let mut names = BTreeSet::new();
    let registry = home.join("registry/cache");
    if exists(&registry)? {
        for source in fs::read_dir(registry)? {
            let entry = source?;
            if !entry.file_type()?.is_dir() { continue; }
            for item in fs::read_dir(entry.path())? {
                let file = item?;
                if file.file_type()?.is_file() && file.path().extension().is_some_and(|v| v=="crate") {
                    names.insert(file.file_name().to_string_lossy().to_ascii_lowercase());
                }
            }
        }
    }
    Ok(names)
}

fn check_cache(root: &Path, home: &Path) -> Result<()> {
    let lock = text(&root.join("Cargo.lock"))?;
    let pattern = Regex::new(r#"name = "([^"]+)"\nversion = "([^"]+)"\nsource = "registry\+"#)?;
    let files = cached(home)?;
    let mut missing = 0;
    for row in pattern.captures_iter(&lock) {
        let name = format!("{}-{}.crate",&row[1],&row[2]);
        if !files.contains(&name.to_ascii_lowercase()) {
            missing += 1;
            eprintln!("Missing crate: {name}");
        }
    }
    require(missing==0,&format!("{missing} locked crates missing in {}. Fetch locked dependencies using this Cargo home.",home.display()))
}

fn packages(metadata: &Value) -> Result<Vec<&Value>> {
    let mut nodes = BTreeMap::new();
    for node in metadata["resolve"]["nodes"].as_array().ok_or("missing dependency graph")? {
        nodes.insert(field(node,"id")?,node);
    }
    let mut list = BTreeMap::new();
    for item in metadata["packages"].as_array().ok_or("missing packages")? {
        list.insert(field(item,"id")?,item);
    }
    let members = metadata["workspace_members"].as_array().ok_or("no workspace members")?;
    let mut stack = members.iter().map(|id|id.as_str().ok_or("invalid workspace member")).collect::<std::result::Result<Vec<_>,_>>()?;
    let mut seen = BTreeSet::new();
    let mut output = vec![];
    while let Some(id) = stack.pop() {
        if !seen.insert(id) { continue; }
        let node = nodes.get(id).ok_or("unresolved dependency")?;
        for dep in node["deps"].as_array().ok_or("missing dependency list")? { stack.push(field(dep,"pkg")?); }
        if !members.iter().any(|m| m==id) { output.push(*list.get(id).ok_or("missing package")?); }
    }
    require(!output.is_empty(),"empty dependency graph")?;
    Ok(output)
}

fn row(groups: &mut Groups, license: &str, name: &str, version: &str, source: &str) {
    groups.entry(license.into()).or_default().insert(format!("{name} {version} {source}"),
        format!("| {name} | {version} | {source} |"));
}

fn render(groups: Groups, count: usize, level: &str) -> String {
    let mut output = format!("{count} packages.");
    for (license,items) in groups {
        output.push_str(&format!("\n\n{level} {license} ({})\n\n| Name | Version | Source |\n| --- | --- | --- |",items.len()));
        for line in items.values() { output.push('\n'); output.push_str(line); }
    }
    output
}

fn rust_list(root: &Path, list: &[&Value], tree: &str, target: &str) -> Result<String> {
    let keys = Regex::new(r"(?m)^(\S+) v(\S+)")?.captures_iter(tree)
        .map(|r|format!("{} {}",&r[1],&r[2])).collect::<BTreeSet<_>>();
    require(!keys.is_empty(),"empty Windows dependency tree")?;
    let (mut windows,mut others) = (Groups::new(),Groups::new());
    let mut count = 0;
    for item in list {
        let name = field(item,"name")?;
        let version = field(item,"version")?;
        let license = match item["license"].as_str().filter(|s| !s.is_empty()) {
            Some(s) => s,
            None if item["license_file"].is_string() => "Custom license file",
            _ => return Err(format!("{name} {version} declares no license").into())
        };
        let source = match item["source"].as_str() {
            Some("registry+https://github.com/rust-lang/crates.io-index") => "crates.io".to_owned(),
            Some(s) => s.to_owned(),
            None => Path::new(field(item,"manifest_path")?).parent().ok_or("missing package folder")?
                .strip_prefix(root)?.to_string_lossy().replace('\\',"/")
        };
        let table = if keys.contains(&format!("{name} {version}")) { count += 1; &mut windows } else { &mut others };
        row(table,license,name,version,&source);
    }
    require(count>0,"no dependency in default Windows build")?;
    Ok(format!("\n### Used by the Windows build\n\nDefault features on {target}.\n\n{}\n\n### Other platforms and optional features only\n\nNot part of the default Windows build. Linux, macOS, web, mobile and optional features bring these in.\n\n{}",
        render(windows,count,"####"),render(others,list.len()-count,"####")))
}

fn license_files(dir: &Path, files: &mut BTreeSet<PathBuf>) -> Result<()> {
    for entry in fs::read_dir(dir)? {
        let item = entry?;
        let path = item.path();
        let kind = item.file_type()?;
        if kind.is_dir() { license_files(&path,files)?; continue; }
        require(kind.is_file(),"linked crate entry")?;
        let name = item.file_name().to_string_lossy().to_ascii_uppercase();
        let inside = dir.file_name().unwrap_or_default().to_string_lossy().to_ascii_uppercase();
        let notice = ["LICENSE","LICENCE","COPYING","COPYRIGHT","NOTICE","UNLICENSE"].iter().any(|prefix|name.starts_with(*prefix)) ||
            matches!(inside.as_str(),"LICENSE"|"LICENCE"|"LICENSES"|"LICENCES");
        let ext = path.extension().unwrap_or_default().to_string_lossy().to_ascii_lowercase();
        if notice && !matches!(ext.as_str(),"rs"|"c"|"h"|"cpp"|"py"|"go"|"png"|"jpg"|"svg") { files.insert(path); }
    }
    Ok(())
}

fn crate_texts(list: &[&Value]) -> Result<String> {
    let mut texts = BTreeMap::<String,(String,BTreeSet<String>)>::new();
    let mut without = Vec::new();
    for item in list {
        if !item["source"].is_string() { continue; }
        let dir = Path::new(field(item,"manifest_path")?).parent().ok_or("missing crate folder")?;
        let mut files = BTreeSet::new();
        license_files(dir,&mut files)?;
        if let Some(name) = item["license_file"].as_str() { files.insert(dir.join(name)); }
        let label = format!("{} {}", field(item,"name")?,field(item,"version")?);
        if !files.iter().any(|f| f.parent()==Some(dir)) {
            without.push(format!("{} ({})",label,item["license"].as_str().unwrap_or("")));
        }
        for path in files {
            let relative = path.strip_prefix(dir)?.to_string_lossy().replace('\\',"/");
            let body = text(&path)?.trim().to_owned();
            texts.entry(digest(body.as_bytes())).or_insert_with(||(body,BTreeSet::new())).1
                .insert(format!("{label} ({relative})"));
        }
    }
    without.sort();
    let mut lines = vec!["License and notice texts copied from the locked crates.io packages.".into(),
        "Generated by xmake ws notices generate. Do not edit.".into(),String::new(),
        format!("Packages that ship no license file at their top level ({}):",without.len())];
    lines.extend(without);
    let mut sorted = BTreeMap::new();
    for (key,(body,owners)) in texts {
        sorted.insert(format!("{} {key}",owners.first().ok_or("missing package owner")?),(body,owners));
    }
    for (body,owners) in sorted.into_values() {
        lines.extend([String::new(),"=".repeat(78)]);
        lines.extend(owners);
        lines.extend(["-".repeat(78),body]);
    }
    Ok(lines.join("\n")+"\n")
}

fn website_list(lock: &Value) -> Result<String> {
    let mut packages = BTreeMap::new();
    for (path,item) in lock["packages"].as_object().ok_or("missing website lock packages")? {
        if path.is_empty() { continue; }
        let name = path.rsplit("node_modules/").next().ok_or("missing package name")?;
        let version = field(item,"version")?;
        let entry = packages.entry((name,version)).or_insert((item["license"].as_str().filter(|s|!s.is_empty())
            .unwrap_or("No license in lockfile"), "",false));
        if item["inBundle"] == true { entry.2 = true; }
        else {
            let url = item["resolved"].as_str().unwrap_or("");
            entry.1 = if url.starts_with("https://registry.npmjs.org/") {"npm"} else {url};
        }
    }
    require(!packages.is_empty(),"empty website lockfile")?;
    let mut groups = Groups::new();
    let count = packages.len();
    for ((name,version),(license,source,bundled)) in packages {
        let mut fields = vec![];
        if !source.is_empty() { fields.push(source); }
        if bundled { fields.push("bundled in a parent package"); }
        row(&mut groups,license,name,version,&fields.join(", "));
    }
    Ok(render(groups,count,"###"))
}

fn block(document: &str, name: &str, replacement: &str) -> Result<String> {
    let (begin,end) = (format!("<!-- begin:{name} -->"),format!("<!-- end:{name} -->"));
    require(document.matches(&begin).count()==1 && document.matches(&end).count()==1,"missing or duplicate notice markers")?;
    let start = document.find(&begin).ok_or("missing block start")? + begin.len();
    let stop = document.find(&end).ok_or("missing block end")?;
    require(start<stop,"reversed notice markers")?;
    Ok(format!("{}\n{replacement}\n{}",&document[..start],&document[stop..]))
}

fn compare(name: &str, actual: &str, expected: &str) -> Result<()> {
    if actual == expected { return Ok(()); }
    let differences = actual.lines().zip(expected.lines()).enumerate().filter(|(_, (a,b))|a!=b).take(20)
        .map(|(n,(a,b))|format!("{}: {a} -> {b}",n+1)).collect::<Vec<_>>().join("\n");
    Err(format!("{name} out of date; regenerate notices from the lockfiles.\n{differences}").into())
}

fn upstream(root: &Path, document: &str, git: &str) -> Result<()> {
    require(Path::new(git).is_absolute(), "an absolute Git executable is required")?;
    let projects = ["engine/bevy","engine/bevy_steamworks","engine/bevy_replicon","engine/lightyear","engine/rapier","engine/wasmtime"];
    let sha = Regex::new(r"\b[a-f0-9]{40}\b")?;
    let split = Regex::new(r"(?m)^git-subtree-split: ([a-f0-9]{40})\r?$")?;
    for project in projects {
        let history = |name:&str| -> Result<String> {
            let output = Command::new(git).current_dir(root).args(["log","-1",&format!("--grep=^git-subtree-dir: {name}/*$"),"--format=%b","HEAD"]).output()?;
            require(output.status.success(),"could not read pinned subtree history")?;
            Ok(String::from_utf8(output.stdout)?)
        };
        let mut record = history(project)?;
        if record.trim().is_empty() && project == "engine/wasmtime" {
            // A historical subtree trailer is a Git identity, never a checkout location.
            let history_map = load(&root.join("tools/pipeline/domains/build/provenance.json"))?;
            let previous = &history_map["wasmtime"]["previousSubtree"];
            require(history_map["schema"]==1 && history_map["wasmtime"]["current"]==project &&
                previous==&json!(["libraries","wasmtime"]), "wrong historical Wasmtime subtree identity")?;
            record = history(&format!("{}/{}",previous[0].as_str().unwrap(),previous[1].as_str().unwrap()))?;
        }
        let pin = split.captures(&record).ok_or_else(||format!("full subtree history required for {project}"))?;
        let row = document.lines().find(|line|line.starts_with(&format!("| {tick}{project}{tick} |", tick=char::from(96))))
            .ok_or_else(||format!("missing notice row for {project}"))?;
        let recorded = sha.find_iter(row).map(|m|m.as_str()).collect::<Vec<_>>();
        require(recorded==[&pin[1]],&format!("{project} notice differs from subtree pin {}",&pin[1]))?;
    }
    Ok(())
}

fn versions(root: &Path, document: &str) -> Result<()> {
    let pins = root.join("tools/pipeline/backends/windows");
    let catalog = load(&pins.join("packages.json"))?;
    let rust = load(&pins.join("rust.json"))?;
    let mut labels = BTreeMap::new();
    labels.insert("Rust".to_string(),field(&rust,"Version")?.to_owned());
    let tarball = Regex::new(r"-(\d+(?:\.\d+)*)[^/]*\.tgz$")?;
    let mono = Regex::new(r"^mono/([^/]+)/.+$")?;
    let mut components = 0;
    for (key,entry) in catalog.as_object().ok_or("invalid tool catalog")? {
        let label = match key.as_str() {
            "xmake"=>"Xmake","zig"=>"Zig","odin"=>"Odin","wasi"=>"WASI SDK","node"=>"Node.js","dotnet"=>".NET SDK",
            "monowasi"|"monosdk"|"monotargets"=> { components += 1; "Mono WASI" },
            "luauc"=>"\x60luau-compile\x60", "luau"=>"Luau","asc"=>"asc","binaryen"=>"Binaryen","long"=>"long","c3"=>"c3c",
            _ => return Err(format!("missing notice label for {key}").into())
        };
        let version = if label == "Mono WASI" {
            let path = field(entry,"Directory")?;
            let parts = mono.captures(path).ok_or_else(|| format!("malformed {key} directory: {path}"))?;
            parts[1].to_owned()
        } else if matches!(key.as_str(),"binaryen"|"long") {
            let pin = tarball.captures(field(entry,"Url")?).ok_or("missing package version")?;
            if key=="binaryen" { pin[1].split('.').next().unwrap_or("").to_owned() } else { pin[1].to_owned() }
        } else {
            field(entry,"Directory")?.split('/').nth(1).filter(|s|!s.is_empty()).ok_or("invalid tool directory")?.to_owned()
        };
        if let Some(old) = labels.insert(label.to_owned(), version.clone()) {
            require(old==version, &format!("{label} component pins differ: {old} and {version}"))?;
        }
    }
    require(components==3,"all three Mono WASI components are required")?;
    let flat = document.split_whitespace().collect::<Vec<_>>().join(" ");
    for (label,expected) in labels {
        let pattern = Regex::new(&format!(r"(?:^|[^\w-]){} (\d[\w.-]*|dev-[\w.-]+)",regex::escape(&label)))?;
        require(pattern.is_match(&flat),&format!("missing notice version for {label}"))?;
        for found in pattern.captures_iter(&flat) {
            require(found[1].trim_end_matches('.')==expected, &format!("{label} notice says {}, pin is {expected}",&found[1]))?;
        }
    }
    Ok(())
}

fn bundle(root: &Path) -> Result<()> {
    let body = text(&root.join("LICENSES/third-party/website-bundle.txt"))?;
    let document = text(&root.join("THIRD-PARTY-NOTICES.md"))?;
    let lock = load(&root.join("website/package-lock.json"))?;
    let table = document.split_once("## Code inside the built website\n")
        .and_then(|(_, tail)| tail.split_once("\n## Website packages\n"))
        .map(|(section, _)| section).ok_or("missing shipped website notice section")?;
    let row = Regex::new(r"(?m)^\| `([^`]+)` \| (\S+) \| ([^|]+?) \| ((?:Pagefind )?[^|]+package-lock\.json) \|$")?;
    let mut expected = BTreeMap::new();
    for entry in row.captures_iter(table) {
        let label = entry[1].to_owned();
        let source = &entry[4];
        require(matches!(source, "website/package-lock.json"
            | "Pagefind pagefind_ui/default/package-lock.json"
            | "Pagefind pagefind_ui/component/package-lock.json"
            | "Pagefind pagefind_web_js/package-lock.json"),
            &format!("unexpected shipped website lock source for {label}: {source}"))?;
        let item = (entry[2].to_owned(), entry[3].to_owned(), source.to_owned());
        require(expected.insert(label.clone(), item).is_none(), &format!("repeated shipped website package {label}"))?;
    }
    require(!expected.is_empty(), "missing shipped website packages")?;

    let header = Regex::new(r"^npm (\S+) (\S+) \((.+)\), locked in (\S.*)$")?;
    for line in body.lines().filter(|line| line.starts_with("npm ")) {
        let entry = header.captures(line).ok_or("malformed website bundle package header")?;
        let label = &entry[1];
        let (version, license, source) = expected.remove(label)
            .ok_or_else(|| format!("unknown or repeated website bundle package {label}"))?;
        require(version == entry[2] && license == entry[3] && source == entry[4],
            &format!("website bundle package {label} differs from the shipped notice"))?;
        if source == "website/package-lock.json" {
            require(lock["packages"][format!("node_modules/{label}")]["version"] == version,
                &format!("website bundle {label} {version} differs from the lockfile"))?;
        }
    }
    require(expected.is_empty(), &format!("missing website bundle packages: {}",
        expected.keys().map(String::as_str).collect::<Vec<_>>().join(", ")))
}

fn output(root: &Path, spec: &Value) -> Result<()> {
    let id = field(spec,"id")?;
    if id=="cache" { return check_cache(root, Path::new(field(spec,"home")?)); }
    if id=="literal-cache-home" {
        let scratch = scratch(root,spec)?;
        let home = scratch.join("home [one]");
        let actual = home.join("registry/cache/index [two]");
        let decoy = scratch.join("home o/registry/cache/index t");
        mkdir(&actual)?; mkdir(&decoy)?;
        fs::write(actual.join("sample-1.2.3.crate"),"valid")?;
        fs::write(decoy.join("unexpected.crate"),"unexpected")?;
        return require(cached(&home)? == BTreeSet::from(["sample-1.2.3.crate".into()]),"nonliteral cache enumeration");
    }
    if id=="website-bundle" { return bundle(root); }
    let notice = root.join("THIRD-PARTY-NOTICES.md");
    let license = root.join("LICENSES/third-party/rust-crates.txt");
    let current = text(&notice)?;
    if id=="tool-versions" || id=="upstream-revisions" {
        let bare = block(&block(&current,"rust","")?,"website","")?;
        return if id=="tool-versions" { versions(root,&bare) } else { upstream(root,&bare,field(spec,"git")?) };
    }
    if id=="website-list" {
        let website = website_list(&load(&root.join("website/package-lock.json"))?)?;
        return compare("website list",&current,&block(&current,"website",&website)?);
    }
    let metadata = load(Path::new(field(spec,"metadata")?))?;
    let items = packages(&metadata)?;
    if id=="rust-texts" { return compare("crate license texts",&text(&license)?,&crate_texts(&items)?); }
    let target = load(&root.join("tools/pipeline/backends/windows/rust.json"))?;
    let section = rust_list(root,&items,&text(Path::new(field(spec,"tree")?))?,field(&target,"Target")?)?;
    let generated = block(&current,"rust",&section)?;
    if id=="rust-list" { return compare("Rust list",&current,&generated); }
    require(id=="generate" && spec["write"]==true, "regeneration requires the explicit writer")?;
    let website = website_list(&load(&root.join("website/package-lock.json"))?)?;
    let complete = block(&generated,"website",&website)?;
    let texts = crate_texts(&items)?;
    ordinary(&notice,true)?;
    if exists(&license)? { ordinary(&license,true)?; }
    else { mkdir(license.parent().ok_or("missing license parent")?)?; }
    require(text(&notice)? == current, "notice changed during generation")?;
    fs::write(notice,complete)?;
    fs::write(license,texts)?;
    Ok(())
}

pub fn run(root: &Path, spec: &Value) -> Result<Value> {
    let id = field(spec,"id")?;
    output(root,spec)?;
    Ok(json!({"id":id,"result":"pass"}))
}
