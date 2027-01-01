use super::*;
#[path="surfaces.rs"] mod surfaces;
pub use surfaces::{code,retired,retired_language,revision};
pub const TABLE:&str="markdowns/plan/coverage/fixtures.md";
pub const CATALOG:&str="tools/pipeline/domains/build/catalog.json";
pub type Findings=BTreeSet<String>;
pub struct Snapshot {
    pub files:BTreeMap<String,String>, pub list:V, pub frozen:V, pub inv:V, pub catalog:V, pub migration:V
}
pub fn sources(ctx:&Context)->Result<Vec<String>>{
    let root=&ctx.root;
    let files=String::from_utf8(git(root,&ctx.request,&["ls-files","-z","--cached","--others","--exclude-standard","--",".",":!engine",":!LICENSES"])?)?;
    let mut names=BTreeSet::new();
    for name in files.split_terminator('\0') {
        safe(name)?;
        if !root.join(name).try_exists()?{continue}
        require!(names.insert(name.to_string()),"duplicate source {name}");
    }
    require!(!names.is_empty(),"empty checkout");
    Ok(names.into_iter().collect())
}
fn field<'a>(v:&'a V,k:&str)->&'a str {v[k].as_str().unwrap_or("")}
fn check_set(out:&mut Findings,key:&str,actual:BTreeSet<String>,expected:&V)->Result<()>{
    let frozen=array(expected)?.iter().map(|v|string(v).map(str::to_owned)).collect::<Result<BTreeSet<_>>>()?;
    for x in actual.symmetric_difference(&frozen){out.insert(format!("{key}:{x}"));}
    Ok(())
}
pub fn open(list:&V)->Result<Vec<String>>{
    let mut pending=Vec::new();
    for row in array(&list["Adapters"])? {
        if row["Decision"]=="rewrite" && row["State"]!="done" {
            let mut key=field(row,"Path").to_string();
            if let Some(part)=row["Part"].as_str(){key.push(' ');key.push_str(part)}
            pending.push(format!("rewrite {}: {key}",field(row,"State")))
        }
    }
    for check in array(&list["Heavy"])? {
        if check["State"]!="passed"{pending.push(format!("{}: {}",field(check,"State"),field(check,"Id")))}
    }
    Ok(pending)
}
impl Snapshot {
    pub fn load(ctx:&Context)->Result<Self>{
        let dir=ctx.root.join(REGISTRY);
        let list=read(dir.join("consumers.json"))?;
        let mut files=BTreeMap::new();
        for name in sources(ctx)? {
            let path=ctx.root.join(&name);
            if !path.try_exists()? {continue}
            ordinary(&path)?;
            let contents=if array(&list["Excluded"])?.iter().any(|x|x["Path"]==name) {String::new()}
                else {String::from_utf8_lossy(&fs::read(path)?).into_owned()};
            files.insert(name,contents);
        }
        let frozen=read(dir.join("fixtures.json"))?;
        require!(read(ctx.root.join("tools/tests/register.json"))?["Rows"]==frozen["Rows"],"fixture registry differs from frozen rows");
        let current=read(ctx.root.join("tools/tests/expected.json"))?;
        for key in ["Packages","Experiences","Catalog","Languages"]{
            require!(current[key]==ctx.inventory[key],"discovery inventory changed: {key}");
        }
        for suite in array(&ctx.inventory["Suites"])?{
            let rows=array(&current["Suites"])?;
            require!(rows.iter().filter(|r|r["Id"]==suite["Id"]).count()==1&&
                rows.iter().any(|r|r["Id"]==suite["Id"]&&r["Cases"]==suite["Cases"]),"registered suite drift: {}",suite["Id"]);
        }
        Ok(Self{files,list,frozen,inv:ctx.inventory.clone(),
            catalog:read(ctx.root.join(CATALOG))?,migration:read(dir.join("migration.json"))?})
    }
    fn scope(&self,out:&mut Findings)->Result<()>{
        let list=&self.list;
        let names=&list["Names"];
        let rows=array(&list["Consumers"])?;
        let adapters=array(&list["Adapters"])?;
        let folders=array(&list["AdapterFolders"])?;
        let excluded=array(&list["Excluded"])?;
        let join=|mut names:Vec<&str>|{names.sort_by_key(|s|s.to_ascii_lowercase());names.join(",")};
        let scope=format!("search {}\nsymbol {}\nretired {}\nexcluded {}\nadapter folders {}\nfolder rows {}",
            field(names,"Search"),field(names,"SymbolPattern"),field(names,"Retired"),
            join(excluded.iter().map(|r|field(r,"Path")).collect()),
            join(folders.iter().map(|r|r.as_str().unwrap_or("")).collect()),
            join(rows.iter().chain(adapters).map(|r|field(r,"Path")).filter(|p|p.ends_with('/')).collect()));
        if sha(scope)!="97B79C6DAD1B512DA05A976442FAABB53356939AC96145B5829F5A4A8048F04E"{out.insert("scope".into());}
        let mut ids=BTreeSet::new();
        let mut covered=BTreeSet::new();
        let added=array(&self.migration["Consumers"])?;
        require!(self.migration["schema"]==1&&added.len()==385&&added.iter().enumerate().all(|(n,row)|
            row["Id"]==format!("M{:03}",n+1)&&row["Disposition"]=="keep"&&!field(row,"Path").ends_with('/')),
            "supplemental consumer inventory changed");
        // Retain the historical IDs for the R0 controls. Only the exact rows
        // retired from 305459cd may be absent from the current checkout.
        let mut retired_rows=Vec::new();
        for row in rows.iter().chain(added) {
            let path=string(&row["Path"])?;
            let id=string(&row["Id"])?;
            if !ids.insert(id)||!covered.insert(path) {out.insert(format!("duplicate:{id}"));}
            if !matches!(field(row,"Disposition"),"keep"|"rename"|"migrate")||field(row,"Note").trim().is_empty(){out.insert(format!("note:{path}"));}
            if path.ends_with(".ps1") || path.ends_with(".psd1") {
                retired_rows.push(format!("{id} {path} {} {}",field(row,"Disposition"),field(row,"Holds")));
                if self.files.contains_key(path){out.insert(format!("old:{path}"));}
                if let Some(needle)=row["Holds"].as_str(){
                    let driver="tools/pipeline/domains/build/slot_driver.lua";
                    if !self.files.get(driver).is_some_and(|src|code(driver,src).contains(needle)){
                        out.insert(format!("holds:{driver}"));
                    }
                }
            }else if path.ends_with('/') {
                if !matches!(path,"markdowns/"|"documents/"){out.insert("scope".into());}
                if !self.files.keys().any(|f|f.starts_with(path)){out.insert(format!("missing:{path}"));}
            }else if let Some(raw)=self.files.get(path){
                if let Some(needle)=row["Holds"].as_str(){
                    if !code(path,raw).contains(needle){out.insert(format!("holds:{path}"));}
                }
            }else{out.insert(format!("missing:{path}"));}
        }
        if sha(retired_rows.join("\n"))!="C4077F9A58AAB0C2A9AD922BB4260E5D3771D91F0FC6ED3E23781D4BBF046336"{
            out.insert("retired consumer inventory".into());
        }
        for (letter,n) in [("C",16),("D",456)] {
            for i in 1..=n {let id=format!("{letter}{i:02}");if !ids.contains(id.as_str()){out.insert(format!("required:{id}"));}}
        }
        for (id,path) in [
            ("D490","game/client/initial_window.rs"),
            ("D491","game/runtime/launch/steady_initial_start.rs"),
            ("D492","tools/pipeline/domains/launch/native/src/steady_initial.rs"),
            ("D493","tools/pipeline/domains/launch/steady_initial_window.lua"),
        ] {
            if !rows.iter().any(|row| row["Id"]==id && row["Path"]==path && row["Disposition"]=="keep") {
                out.insert(format!("required:{id}"));
            }
        }
        for row in adapters.iter().chain(excluded){covered.insert(string(&row["Path"])?);}
        let owned=array(&self.inv["Packages"])?.iter().chain(array(&self.inv["Experiences"])?).filter(|r|r["State"]=="current")
            .map(|r|format!("{}/",field(r,"Path"))).collect::<Vec<_>>();
        let re=Regex::new(&format!("(?i){}",field(names,"Search")))?;
        for (path,src) in &self.files {
            if !covered.contains(path.as_str()) && !path.starts_with("markdowns/") && !path.starts_with("documents/") &&
                !owned.iter().any(|p|path.starts_with(p)) && re.is_match(src) {out.insert(format!("unlisted:{path}"));}
            if folders.iter().any(|f|path.starts_with(&format!("{}/",f.as_str().unwrap_or("")))) &&
                !adapters.iter().any(|r|r["Path"]==*path||r["Replacement"].as_str().is_some_and(|p|path.starts_with(&format!("{p}/")))){
                out.insert(format!("undecided:{path}"));
            }
            if ["old/",".data/"].iter().any(|p|path.starts_with(p)){out.insert(format!("tracked:{path}"));}
        }
        let ignore=self.files.get(".gitignore").ok_or("missing ignore rules")?;
        for key in ["old",".data"] {
            if !ignore.lines().any(|l|l.trim_matches('/')==key){out.insert(format!("ignore:{key}"));}
        }
        let kept=&list["Kept"];
        for item in array(&kept["Comparisons"])?.iter().chain([&kept["Archive"]]){
            let path=string(item)?;
            if array(&kept["Deliverables"])?.iter().any(|p|path.starts_with(p.as_str().unwrap_or(""))){out.insert(format!("kept:{path}"));}
        }
        Ok(())
    }
    fn decisions(&self,out:&mut Findings)->Result<()>{
        let frozen:V=serde_json::from_str(r#"[{"Path":"sdk/runtimes/luau/adapter.cpp","Decision":"shim","Serves":"Luau API: lua_cpcall, lua_pcall, luaL_error, luaL_sandbox (C++ exceptions)"},{"Path":"sdk/runtimes/dotnet/reactor.c","Decision":"shim","Serves":"Mono embedding API: MONO_ENTER_GC_UNSAFE, driver.h"},{"Path":"sdk/runtimes/dotnet/defer.h","Decision":"shim","Serves":"Mono API: mono_install_assembly_preload_hook, mono_image_open_from_data_with_name"},{"Path":"sdk/runtimes/dotnet/framework.s","Decision":"shim","Serves":"Native build symbols core_image (CoreLib bytes) and copy_passive (replaced by the packer)"},{"Path":"sdk/runtimes/dotnet/network-deny.c","Decision":"shim","Serves":"Native build symbol socket, which libSystem.Native links against"},{"Path":"sdk/runtimes/dotnet/noncrypto.h","Decision":"shim","Serves":"Generated pinvoke table entry SystemNative_GetNonCryptographicallySecureRandomBytes"},{"Path":"tools/addons/dotnet/pack.mjs","Decision":"rewrite","Owner":"Tooling & Builds","ClosedBy":"adapter-bytes","Replacement":"tools/addons/dotnet/pack","State":"done","Result":"workspace/consumers-built"},{"Path":"tools/addons/dotnet/validate.mjs","Decision":"rewrite","Owner":"Tooling & Builds","ClosedBy":"validator-refuses","Replacement":"tools/addons/dotnet/pack","State":"done","Result":"workspace/consumers-built"},{"Path":"tools/addons/dotnet/build.ps1","Part":"Build-ManagedPayload","Decision":"rewrite","Owner":"Tooling & Builds","ClosedBy":"adapter-bytes","Replacement":"tools/addons/dotnet/pack","State":"done","Result":"workspace/consumers-built"},{"Path":"tools/addons/dotnet/bindings.ps1","Decision":"keep","Reason":"Filters the table from the MSBuild generator."},{"Path":"tools/addons/dotnet/bindings.proj","Decision":"keep","Reason":"Drives the MSBuild generator."}]"#)?;
        let bad:V=serde_json::from_str(r#"[{"Id":"wrong-magic","Offset":1,"Message":"not a core Wasm module"},{"Id":"truncated","Drop":1,"Message":"invalid module"},{"Id":"framework-byte","FromEnd":1000000,"Message":"framework segment"},{"Id":"export-renamed","Old":"{Symbol}_managed_ticks","New":"{Symbol}_managed_tocks","Message":"{Symbol}_managed_tocks"},{"Id":"memory-renamed","Old":"memory","New":"memorz","Message":"memorz"},{"Id":"import-renamed","Old":"proc_exit","New":"proc_exix","Message":"proc_exix"},{"Id":"import-module","Old":"wasi_snapshot_preview1","New":"wasi_snapshot_preview9","Message":"wasi_snapshot_preview9"}]"#)?;
        let rows=array(&self.list["Adapters"])?;
        for row in array(&frozen)? {
            if rows.iter().filter(|r|r["Path"]==row["Path"]).count()!=1 {out.insert(format!("adapter:{}",field(row,"Path")));}
        }
        for row in rows {
            let path=string(&row["Path"])?;
            let expected=array(&frozen)?.iter().find(|r|r["Path"]==path);
            if expected.is_none_or(|r|["Decision","Part","Owner","ClosedBy","Replacement","State"].iter().any(|&k|r[k]!=row[k])){
                out.insert(format!("adapter:{path}"));
            }
            let exists=if row["Part"]=="Build-ManagedPayload"{
                let active="tools/pipeline/domains/backlog/managed.lua";
                self.files.get(active).is_some_and(|src|code(active,src).contains("Build-ManagedPayload"))
            }else if path.ends_with("bindings.ps1"){
                if self.files.contains_key(path){out.insert(format!("old:{path}"));}
                self.files.contains_key("tools/pipeline/domains/backlog/managed.cs")
            }else{
                self.files.contains_key(path)
            };
            match field(row,"Decision"){
                "shim"|"keep"=>{
                    if !exists{out.insert(format!("missing:{path}"));}
                    if field(row,if row["Decision"]=="shim"{"Serves"}else{"Reason"}).trim().is_empty(){out.insert(format!("serves:{path}"));}
                },
                "rewrite"=>{
                    if row["State"]=="done"{
                        if exists{out.insert(format!("old:{path}"));}
                        if row["Result"]!="workspace/consumers-built"{out.insert(format!("no-result:{path}"));}
                        if !self.files.contains_key(field(row,"Replacement")) && !self.files.keys().any(|p|p.starts_with(&format!("{}/",field(row,"Replacement")))){out.insert(format!("replacement:{path}"));}
                    }else if !exists{out.insert(format!("early:{path}"));}
                },
                _=>{out.insert(format!("decision:{path}"));}
            }
        }
        for row in array(&bad)?{
            if array(&self.list["BadModules"])?.iter().filter(|&x|x==row).count()!=1 {out.insert(format!("bad:{}",field(row,"Id")));}
        }
        if array(&self.list["BadModules"])?.iter().any(|r|!bad.as_array().unwrap().iter().any(|x|x["Id"]==r["Id"])){out.insert("extra-bad".into());}
        let mut checks=receipts::checks().into_iter().collect::<BTreeSet<_>>();
        for row in array(&self.list["Heavy"])?{
            let id=string(&row["Id"])?;
            if !checks.remove(id) || row["State"]!="passed" || row["Result"]!="workspace/consumers-built"{out.insert(format!("no-result:{id}"));}
        }
        for id in checks {out.insert(format!("no-result:{id}"));}
        Ok(())
    }
    fn register(&self,out:&mut Findings)->Result<()>{
        let pattern=Regex::new(r"\[([^\]]+)\]\(([^)#]+)#([^)]+)\)")?;
        let mut rows=BTreeMap::new();
        let mut section="";
        for line in self.files.get(TABLE).ok_or("no fixture register")?.lines(){
            if line.starts_with("## Scene"){section="Scene"}
            if line.starts_with("## Project"){section="Support"}
            if line.starts_with("## Validation"){section="Validation"}
            if !(line.starts_with("| E")&&line.as_bytes().get(3).is_some_and(u8::is_ascii_digit)){continue}
            let cells=line.split('|').map(str::trim).collect::<Vec<_>>();require!(cells.len()>=6,"malformed fixture row");
            let source=cells[2].replace(char::from(96),"");
            let mut checks=Vec::new();
            for link in pattern.captures_iter(cells[3]){
                let mut path=vec!["markdowns","plan","coverage"];
                for part in link[2].split('/'){match part{".."=>{path.pop().ok_or("bad register path")?;},"."=>{},_=>path.push(part)}}
                let present=self.files.get(&path.join("/")).is_some_and(|src|src.lines().filter(|l|l.starts_with('#')).any(|line|{
                    let slug=line.trim_start_matches('#').trim_start().to_ascii_lowercase().chars()
                        .filter(|c|c.is_ascii_alphanumeric() || " _-".contains(*c)).collect::<String>().replace(' ',"-");
                    slug==link[3]
                }));
                if !present {out.insert("heading".into());}
                checks.push(format!("{}={}#{}",&link[1],path.last().ok_or("empty link")?,&link[3]));
            }
            let row=(section,cells[1],checks.join(","),sha(cells[4])[..16].to_ascii_lowercase());
            if rows.insert(source,row).is_some(){out.insert("duplicate-row".into());}
        }
        let mut known=BTreeSet::new();
        for row in array(&self.frozen["Rows"])?{
            let cols=string(row)?.split(';').collect::<Vec<_>>(); require!(cols.len()==5 && known.insert(cols[2]),"malformed frozen row");
            if let Some((sec,id,checks,hash))=rows.get(cols[2]){
                if *sec!=cols[0]||*id!=cols[1]{out.insert("section".into());}
                if checks!=cols[3]{out.insert("links".into());}
                if hash!=cols[4]{out.insert("disposition".into());}
            }else{out.insert("missing-row".into());}
        }
        if rows.keys().any(|p|!known.contains(p.as_str())){out.insert("unknown-row".into());}
        for (key,n) in [("Scene",48),("Support",35),("Validation",45)]{
            if rows.values().filter(|v|v.0==key).count()!=n{out.insert(format!("count:{key}"));}
        }
        let link=&self.list["Network"];
        let mut text=vec![field(link,"Origin").to_owned(),link["Seed"].to_string(),field(link,"DeclaredBeforeRun").to_owned()];
        for key in ["Average","Impaired"]{let x=&link[key];text.push(format!("{key} {} {} {}",x["OneWayMs"],x["JitterMs"],x["LossPercent"]))}
        let cases=array(&self.list["Scenarios"])?;
        for (group,n) in [("identity",5),("impairment",6),("rejoin",7)]{
            if !cases.iter().any(|r|r["Name"]==group){out.insert(format!("group:{group}"));}
            for i in 1..=n{
                let id=format!("R4-{}-{i:02}",group.to_uppercase());
                if cases.iter().filter(|r|r["Id"]==id).count()!=1{out.insert(format!("case:{id}"));}
            }
        }
        for row in cases{
            let id=field(row,"Id");
            for k in ["Setup","Action","Expect","MustFail","Owner"]{if field(row,k).trim().is_empty(){out.insert(format!("invalid:{id}:{k}"));}}
            if !matches!(row["Stage"].as_u64(),Some(1|3)){out.insert(format!("invalid:{id}:Stage"));}
            if !rows.get(field(row,"Source")).is_some_and(|r|r.2.split(',').any(|s|s.starts_with(&format!("{}=",field(row,"Check"))))){out.insert(format!("unmapped:{id}"));}
            text.push(["Id","Name","Check","Stage","Owner","Source","Setup","Action","Expect","MustFail"].map(|k|if k=="Stage"{row[k].to_string()}else{field(row,k).to_owned()}).join("\t"));
        }
        if sha(text.join("\n"))!="CCF1FCA67B308649EE84C4821F9786C6B6A381C61B5BC2CAE74D7FB610B0E829"{out.insert("scenarios".into());}
        Ok(())
    }
    pub fn findings(&self)->Result<Findings>{
        let mut out=Findings::new();
        self.scope(&mut out)?;
        self.decisions(&mut out)?;
        self.register(&mut out)?;
        surfaces::inspect(self,&mut out)?;
        Ok(out)
    }
}
pub fn production(ctx:&Context,id:&str,spec:&V)->Result<V>{
    match id {
        "begin"=>Ok(json!({"fingerprint":receipts::fingerprint(ctx)?})),
        "finish"=>receipts::finish(ctx,spec),
        "audit"=>{
            let snapshot=Snapshot::load(ctx)?;
            let out=snapshot.findings()?;
            require!(out.is_empty(),"source findings: {out:?}");
            require!(open(&snapshot.list)?.is_empty(),"open consumer work");
            receipts::audit(ctx)
        },
        _=>Err("unknown consumers command".into())
    }
}
