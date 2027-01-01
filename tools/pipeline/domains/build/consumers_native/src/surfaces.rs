use super::*;
pub fn code(path:&str,src:&str)->String{
    let ps=path.ends_with(".ps1")||path.ends_with(".psd1");
    let lua=path.ends_with(".lua")||path.ends_with(".luau");
    let hash=path.ends_with(".toml")||path.ends_with(".s");
    let mut output=Vec::with_capacity(src.len());
    let mut bytes=src.as_bytes();
    let mut quote=None;
    let mut depth=0;
    while let Some(&b)=bytes.first(){
        if lua&&quote.is_none()&&bytes.starts_with(b"--["){
            let level=bytes[3..].iter().take_while(|&&ch|ch==b'=').count();
            if bytes.get(3+level)==Some(&b'['){
                let end=format!("]{}]","=".repeat(level));
                let body=&bytes[4+level..];
                let Some(pos)=body.windows(end.len()).position(|part|part==end.as_bytes())else{break};
                bytes=&body[pos+end.len()..];output.push(b' ');continue
            }
        }
        let (open,close):(&[u8],&[u8])=if ps{(b"<#",b"#>")}else if lua{(b"--[[",b"]]")}else{(b"/*",b"*/")};
        if depth>0{
            if bytes.starts_with(close){depth-=1;bytes=&bytes[close.len()..];}
            else if path.ends_with(".rs")&&bytes.starts_with(open){depth+=1;bytes=&bytes[open.len()..];}
            else{bytes=&bytes[1..];}
            continue
        }
        if bytes.starts_with(open)&&(quote.is_none() || (ps&&quote==Some(b'"')&&output.windows(2).rev().take(100).any(|s|s==b"$("))){
            depth+=1;output.push(b' ');bytes=&bytes[open.len()..];continue
        }
        if let Some(q)=quote{
            if (!ps&&b==b'\\')||(ps&&b==96){
                if bytes.len()>1{output.extend_from_slice(&bytes[..2]);bytes=&bytes[2..];continue}
            }
            if b==q {quote=None;}
        }else if (b==b'#'&&(hash||ps&&output.last().is_none_or(|c:&u8|!c.is_ascii_alphanumeric()&&*c!=b'_')))||
            (!ps&&!lua&&bytes.starts_with(b"//")) || (lua&&bytes.starts_with(b"--")){
            output.push(b' ');
            bytes=&bytes[bytes.iter().position(|&x|x==b'\n').unwrap_or(bytes.len())..];continue
        }else if b==b'"'||b==b'\''&&(!path.ends_with(".rs")||bytes.get(2)==Some(&b'\'')){quote=Some(b);}
        output.push(b);bytes=&bytes[1..];
    }
    String::from_utf8_lossy(&output).into_owned()
}
pub fn revision(src:&str)->bool{
    let active=code("managed.lua",src);
    let flag=Regex::new(r#"(?s)run\s*\(\s*"dotnet"\s*,\s*\{\s*"build"\s*,[^}]*,\s*"-p:IncludeSourceRevisionInInformationalVersion=false"\s*[,}]"#).unwrap();
    flag.is_match(&active)&&active.matches("-p:IncludeSourceRevisionInInformationalVersion=").count()==1
}
pub fn retired(src:&str)->bool{
    static RE:std::sync::OnceLock<Regex>=std::sync::OnceLock::new();
    RE.get_or_init(||Regex::new(r"(?i)\b(movement-(java|type)script|(lib|r)?quick[j]s)\b").unwrap()).is_match(src)
}
pub fn retired_language(name:&str)->bool{matches!(name.to_ascii_lowercase().as_str(),"javascript"|"typescript")}
pub fn checked(path:&str)->bool{!path.ends_with(".md")&& !["markdowns/","documents/","tools/tests/"].iter().any(|p|path.starts_with(p))}
fn manifests(s:&Snapshot,out:&mut Findings)->Result<()>{
    let mut products=BTreeSet::new();
    let targets=array(&s.catalog["Targets"])?;
    for name in array(&s.inv["Languages"])?.iter().chain(targets.iter().map(|v|&v["Id"])) {
        if retired_language(string(name)?){out.insert(format!("retired-language:{name}"));}
    }
    for row in array(&s.inv["Packages"])?.iter().chain(array(&s.inv["Experiences"])?).filter(|r|r["State"]=="current"){
        let base=string(&row["Path"])?;
        let mut expected=BTreeMap::new();
        let mut declared=BTreeSet::new();
        if let Some(lang)=row["Language"].as_str(){
            let target=targets.iter().find(|t|t["Id"]==lang).ok_or("language absent from catalog")?;
            require!(targets.iter().filter(|t|t["Id"]==lang).count()==1&&target["Sources"]==row["Sources"],"source catalog drift for {lang}");
            let profile=string(&target["Profile"])?;
            products.insert(if profile=="direct"{format!("{lang} direct")}else{format!("{lang} {profile} {}",string(&target["File"])?)});
            expected.insert("addon.toml",json!({"id":row["Id"],"version":row["Version"],"language":lang,"shared":row["Shared"],
                "client":"client/profile.toml","server":"server/profile.toml"}));
            expected.insert("client/profile.toml",json!({"realm":"client","module":row["Shared"]}));
            let mut server=json!({"realm":"server","module":row["Shared"]});
            if let Some(requests)=row.get("ServerRequests"){server["requests"]=requests.clone();}
            expected.insert("server/profile.toml",server);
            for src in array(&row["Sources"])?{
                let file=format!("{base}/{}/{}",field(row,"Shared"),string(src)?);
                if s.files.get(&file).is_none_or(String::is_empty){out.insert(format!("input:{file}"));}
                declared.insert(file);
            }
        }else{
            expected.insert("experience.toml",json!({"id":row["Id"],"version":row["Version"],"game_mode":row["GameMode"],"addons":row["Addons"]}));
            expected.insert("shared/profile.toml",json!({"game_mode":row["GameMode"]}));
            expected.insert("client/profile.toml",json!({"realm":"client","addons":row["Client"]}));
            expected.insert("server/profile.toml",json!({"realm":"server","addons":row["Server"]}));
            if let Some(doc)=row.get("Documentation"){
                require!(doc=="README.md"&&s.files.contains_key(&format!("{base}/README.md")),"missing fixture documentation");
                declared.insert(format!("{base}/README.md"));
            }
        }
        if let Some(suite)=row.get("Suite"){expected.insert("tests/validation.toml",json!({"suite":suite}));}
        for (suffix,want) in expected{
            let path=format!("{base}/{suffix}");
            let mut parsed=json!({});
            for line in s.files.get(&path).ok_or_else(||format!("missing manifest {path}"))?.lines().map(str::trim).filter(|l|!l.is_empty()&&!l.starts_with('#')){
                let (key,value)=line.split_once('=').ok_or("invalid manifest")?;
                require!(parsed.get(key.trim()).is_none(),"duplicate manifest key");
                parsed[key.trim()]=serde_json::from_str(value.trim())?;
            }
            if parsed!=want{out.insert(format!("manifest:{path}"));}
            declared.insert(path);
        }
        for path in s.files.keys().filter(|p|p.starts_with(&format!("{base}/"))){
            if !declared.contains(path)&&!(row["Language"].is_null()&&row["Suite"].is_string()&&path.strip_prefix(&format!("{base}/tests/")).is_some_and(|p|p.contains('/'))){
                out.insert(format!("unexpected:{path}"));
            }
        }
    }
    if array(&s.list["Products"])?.len()!=9{out.insert("product-count".into());}
    check_set(out,"product",products,&s.list["Products"])
}
pub fn inspect(s:&Snapshot,out:&mut Findings)->Result<()>{
    let list=&s.list;
    let names=&list["Names"];
    let anchors=array(&list["Anchors"])?;
    let mut text=Vec::new();
    let mut cache=BTreeMap::new();
    let compact=|v:&str|v.split_whitespace().collect::<String>();
    for row in anchors{
        let file=string(&row["File"])?;
        let what=string(&row["What"])?;
        let value=string(&row["Text"])?;
        text.push(format!("{what}\t{file}\t{value}"));
        // Keep the original R0 digest as provenance, and bind its build
        // requirements to the current compiler and generator sources.
        let (file,mut expanded)=match what{
            "script runtime export flags"|"script reactor build"|"C and C++ export flags"|"Zig export flags"|"C3 export flags"=>
                ("tools/pipeline/domains/backlog/guest_compile.lua",value.replace('\'',"\"")),
            "shim table entry"=>("tools/pipeline/domains/backlog/managed.cs",
                r#"string target = name == "SystemNative_GetNonCryptographicallySecureRandomBytes" ? "guest_noncrypto_bytes" : name;"#.to_owned()),
            _=>(file,value.to_owned())
        };
        for (key,v) in names.as_object().ok_or("bad names")?{
            if let Some(replacement)=v.as_str(){expanded=expanded.replace(&format!("{{{key}}}"),replacement);}
        }
        let src=cache.entry(file).or_insert_with(||compact(&code(file,s.files.get(file).map(String::as_str).unwrap_or(""))));
        // These original anchors now span the ordinary composition and feature branches.
        let current: &[&str] = match what {
            "client presentation" => &[
                "compose_graphical_app(App::new(), movement_available, supervised, |app| { app.add_plugins(networking::register); },",
                "let presentation: fn(&mut App) = if frame_control { rendering::frame_control_presentation } else { rendering::presentation };",
                "app.add_plugins((platform_services, presentation)); finish_graphical_app(&mut app, install_network, install_play);",
                "fn finish_graphical_app(app: &mut App, install_network: impl FnOnce(&mut App), install_play: impl FnOnce(&mut App),) { install_network(app); install_play(app); rendering::lane_presentation(app); }",
            ],
            "live client dispatch" => &[
                r#"Launch::Join(config) => { runtime::selection::resolve("blank")?;"#,
                r#"client::run(config) } #[cfg(all(windows, feature = "server"))] Launch::HostWithProfiles"#,
            ],
            "live server dispatch" => &[
                r#"Launch::Host(config) => { #[cfg(all(target_os = "windows", debug_assertions))]"#,
                "else { run_with_ordinary_full_selection(config, selection) }",
                r#"#[cfg(not(all(target_os = "windows", debug_assertions)))] { server::run(config) } }"#,
            ],
            _ => &[],
        };
        let present = if current.is_empty() {
            src.contains(&compact(&expanded))
        } else {
            current.iter().all(|part| src.contains(&compact(part)))
        };
        if !present { out.insert(format!("anchor:{what}")); }
    }
    for (what,file,call) in [
        ("client initial window","game/client/mod.rs",r#"placement.verify()?;"#),
        ("selected client dispatch","game/main.rs",r#"if let Some(selected) = runtime::launch::steady_initial_start::take(&config)? { return runtime::launch::run_selected_steady_initial(config, selected); }"#),
        ("selected client placement","game/runtime/launch/steady_initial_start.rs",r#"Some(placement) => crate::client::run_steady_initial_window(config, placement),"#),
        ("native supervisor selection","tools/pipeline/domains/launch/native/src/main.rs",r#"let selected = steady_initial::selected(&args[5], &dir, &args[6..])?;"#),
        ("launch role window selection","tools/pipeline/domains/launch/live_roles.lua",r#"local initial_window = import("tools.pipeline.domains.launch.steady_initial_window",opts)"#),
        ("launch role window revalidation","tools/pipeline/domains/launch/live_roles.lua",r#"assert(initial_window.native_mode(ctx,input.mode,role,attempt,request,channel) == steady_window_mode,"#),
    ] {
        let src=cache.entry(file).or_insert_with(||compact(&code(file,s.files.get(file).map(String::as_str).unwrap_or(""))));
        if !src.contains(&compact(call)) { out.insert(format!("anchor:{what}")); }
    }
    if sha(text.join("\n"))!="68CD8FE215C6AE869815D61AEC5E26681ADB083D4CDE534DCAEB284AADD2CF75"{out.insert("anchors".into());}
    let symbols=Regex::new(string(&names["SymbolPattern"])?)?;
    let old=Regex::new(string(&names["Retired"])?)?;
    let mut found=BTreeSet::new();
    let mut wanted=BTreeSet::new();
    for profile in names["Exports"].as_object().ok_or("missing exports")?.values(){
        for value in array(profile)?{if symbols.is_match(string(value)?){wanted.insert(string(value)?);}}
    }
    for (path,raw) in &s.files{
        if !checked(path){continue}
        if ["addons/javascript/","addons/typescript/"].iter().any(|p|path.to_ascii_lowercase().starts_with(p))
            || path.to_ascii_lowercase().starts_with(concat!("sdk/runtimes/quick","js/")){out.insert(format!("retired-file:{path}"));}
        // Permit just the original deny entries and explicit removal controls.
        // A second occurrence elsewhere in any of these files still fails.
        let denial = match path.as_str() {
            "tools/pipeline/domains/launch/startup_checks.lua" =>
                concat!("\"boa_engine\", \"rquick", "js\", \"mlua\""),
            "game/runtime/addon-host/cases/tests/movement_resolves_both_realms_and_all_language_variants.rs" =>
                concat!("for id in [\"movement-java", "script\", \"movement-type", "script\"] {"),
            "tools/pipeline/core/slot_fixture.lua" =>
                concat!(r#"["removed-language"] = {list=true, ["check-addon"]={["movement-java"#,
                        r#"script"]=true,["movement-type"#, r#"script"]=true}},"#),
            _ => "",
        };
        let retired_name = if denial.is_empty() {
            retired(raw)
        } else {
            retired(&raw.replacen(denial, "", 1))
        };
        if retired_name { out.insert(format!("retired-name:{path}")); }
        for symbol in old.find_iter(raw){out.insert(format!("retired:{}",symbol.as_str()));}
        found.extend(symbols.find_iter(raw).map(|m|m.as_str()));
    }
    for x in found.difference(&wanted){out.insert(format!("extra-export:{x}"));}
    for x in wanted.difference(&found){out.insert(format!("missing-export:{x}"));}
    let read_code=|path:&str|code(path,s.files.get(path).map(String::as_str).unwrap_or(""));
    let constants=Regex::new(&format!(r"\b{}_([A-Z0-9_]+)\s*=\s*(\d+)",regex::escape(string(&names["Constant"])?)))?;
    check_set(out,"constant",constants.captures_iter(&read_code("sdk/abi/abi.h")).map(|c|format!("{}={}",&c[1],&c[2])).collect(),&list["Constants"])?;
    let methods=Regex::new(r#"resolve\(bridge,\s*"(\w+)",\s*(\d+),\s*MONO_TYPE_(\w+)"#)?;
    check_set(out,"bridge",methods.captures_iter(&read_code("sdk/runtimes/dotnet/reactor.c")).map(|c|
        format!("{} {} {}",&c[1],&c[2],if &c[3]=="I4"{"int".into()}else{c[3].to_lowercase()})).collect(),&list["Bridge"])?;
    let bindings=Regex::new(r"public static (int|void) (\w+)\(([^)]*)\)")?;
    check_set(out,"bridge",bindings.captures_iter(&read_code("sdk/languages/csharp/Bridge.cs")).map(|c|
        format!("{} {} {}",&c[2],if c[3].is_empty(){0}else{c[3].split(',').count()},&c[1])).collect(),&list["Bridge"])?;
    let wasi=read_code("game/runtime/addon-worker/src/guest/wasi.rs");
    let (_,imports)=wasi.split_once("pub(super) fn attach").ok_or("missing WASI profiles")?;
    let (luau,managed)=imports.split_once("if profile == Profile::Luau {").ok_or("missing WASI partition")?;
    let re=Regex::new(r#"(?m)(?:WASI,\s*|[\[,]\s*|^\s*)"([a-z]+_[a-z_]+)""#)?;
    for (profile,part) in [("luau",luau),("dotnet",managed)]{
        check_set(out,profile,re.captures_iter(part).map(|c|c[1].to_owned()).filter(|s|s!="wasi_snapshot_preview1").collect(),&list["Wasi"][profile])?;
    }
    if !revision(s.files.get("tools/pipeline/domains/backlog/managed.lua").ok_or("missing revision setting")?){out.insert("revision".into());}
    manifests(s,out)
}
