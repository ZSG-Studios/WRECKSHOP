use super::*;
pub struct Product {pub language:String,pub profile:String,pub module:PathBuf,pub payload:PathBuf}
fn select(ctx:&Context,only:Option<&str>)->Result<Vec<Product>>{
    let catalog=read(ctx.root.join(consumers::CATALOG))?;
    let list=read(ctx.root.join(REGISTRY).join("consumers.json"))?;
    let root=ctx.data.join("exports/addons");
    let mut products=Vec::new();
    let mut seen=BTreeSet::new();
    for row in array(&catalog["Targets"])?{
        let lang=string(&row["Id"])?;
        if only.is_some_and(|selected|selected!=lang){continue}
        let profile=string(&row["Profile"])?;
        let file=if profile=="direct"{"addon.wasm"}else{string(&row["File"])?};
        safe(lang)?;safe(profile)?;safe(file)?;
        let expected=if profile=="direct"{format!("{lang} direct")}else{format!("{lang} {profile} {file}")};
        require!(seen.insert(lang)&&array(&list["Products"])?.iter().any(|v|v==&expected)&&
            array(&ctx.inventory["Packages"])?.iter().filter(|p|p["State"]=="current"&&p["Language"]==lang&&
                p["Path"]==format!("addons/{lang}/movement")&&p["Id"]==format!("movement-{lang}")&&p["Sources"]==row["Sources"]).count()==1,
            "wrong product {lang}");
        let payload=root.join(lang).join("movement").join(file);
        let module=if profile=="direct"{payload.clone()}else{root.join("runtimes").join(format!("{profile}.wasm"))};
        ordinary(&module)?;ordinary(&payload)?;
        products.push(Product{language:lang.into(),profile:profile.into(),module,payload});
    }
    require!(products.len()==(if only.is_some(){1}else{9}) && array(&list["Products"])?.len()==9,"unexpected guest products");
    Ok(products)
}
pub fn products(ctx:&Context)->Result<Vec<Product>>{select(ctx,None)}
pub fn product_for(ctx:&Context,language:&str)->Result<Product>{
    select(ctx,Some(language))?.pop().ok_or_else(||"missing guest product".into())
}
fn take<'a>(src:&mut &'a [u8],n:usize)->Result<&'a [u8]>{
    let (value,rest)=src.split_at_checked(n).ok_or("truncated Wasm")?;*src=rest;Ok(value)
}
fn number(src:&mut &[u8])->Result<usize>{
    let mut n=0usize;
    for shift in (0..=28).step_by(7){
        let b=take(src,1)?[0];
        require!(shift<28||b<=15,"Wasm size overflow");
        n|=usize::from(b&127)<<shift;
        if b<128{return Ok(n)}
    }
    Err("invalid Wasm integer".into())
}
pub fn exports(mut bytes:&[u8],values:&V)->Result<bool>{
    require!(take(&mut bytes,8)?==b"\0asm\x01\0\0\0","expected core Wasm");
    let mut found=Vec::new();
    let mut wanted=array(values)?.iter().map(string).collect::<Result<Vec<_>>>()?;
    let mut seen=false;
    while !bytes.is_empty(){
        let section=take(&mut bytes,1)?[0];
        let len=number(&mut bytes)?;
        let mut contents=take(&mut bytes,len)?;
        if section==7{
            require!(!seen,"multiple Wasm export sections");seen=true;
            for _ in 0..number(&mut contents)?{
                let size=number(&mut contents)?;
                found.push(std::str::from_utf8(take(&mut contents,size)?)?);
                take(&mut contents,1)?;number(&mut contents)?;
            }
            require!(contents.is_empty(),"extra bytes in exports");
        }
    }
    found.sort();wanted.sort();Ok(seen&&!wanted.is_empty()&&found==wanted)
}
pub fn damage(bytes:&[u8],row:&V,symbol:&str)->Result<Vec<u8>>{
    let mut copy=bytes.to_vec();
    if let Some(n)=row["Drop"].as_u64(){copy.truncate(bytes.len().checked_sub(n as usize).ok_or("short module")?)}
    else if let Some(n)=row["Offset"].as_u64(){*copy.get_mut(n as usize).ok_or("bad damage offset")?^=255;}
    else if let Some(n)=row["FromEnd"].as_u64(){
        let at=bytes.len().checked_sub(n as usize).ok_or("short framework")?;
        *copy.get_mut(at).ok_or("bad framework offset")?^=255;
    }else{
        let old=string(&row["Old"])?.replace("{Symbol}",symbol);
        let new=string(&row["New"])?.replace("{Symbol}",symbol);
        require!(old.len()==new.len() && old.len()<128,"wrong name lengths");
        for (i,chunk) in bytes.windows(old.len()+1).enumerate(){
            if chunk[0] as usize==old.len() && &chunk[1..]==old.as_bytes(){copy[i+1..i+chunk.len()].copy_from_slice(new.as_bytes());}
        }
    }
    require!(copy!=bytes,"damage did not alter module");Ok(copy)
}
pub fn matches(bytes:&[u8],hash:&str)->bool{hash.len()==64 && sha(bytes)==hash}
pub fn folders(ctx:&Context)->Vec<String>{
    let mut out=vec![ctx.root.to_string_lossy().into_owned()];
    if let Some(home)=ctx.request["home"].as_str().filter(|v|!v.is_empty()){out.push(home.to_owned())}
    out
}
fn build_path_regex(folders:&[String])->Result<Regex>{
    let mut patterns=vec![
        r"\\\\\?\\UNC\\[^\\\x00-\x1f]+\\[^\\\x00-\x1f]+".to_owned(),
        r#"(?-u:\b)[A-Za-z]:[\\/]{1,2}[^\\/:*?"<>|\x00-\x1f\x7f]{1,255}(?:[\\/]|\.[A-Za-z0-9]{1,8}\b)"#.to_owned(),
        r"\\\\[A-Za-z0-9._-]{2,}\\[A-Za-z0-9$._-]{2,}".to_owned(),
        r#"(?:^|[^A-Za-z0-9._-])/(?:(?:home|Users|[A-Za-z]/Users)/[^/\\:*?"<>|\x00-\x1f]{1,255}/|root/[^/\\\x00-\x1f]|mnt/[A-Za-z]/)"#.to_owned()
    ];
    for folder in folders {
        let normalized=folder.replace('\\',"/");
        let mut parts=normalized.split('/').filter(|s|!s.is_empty()).map(regex::escape).collect::<Vec<_>>();
        if parts.is_empty(){continue}
        if parts[0].len()==2&&parts[0].ends_with(':'){
            parts[0]=format!(r"(?:{}|(?:^|[^a-z0-9._-])(?:-[il])?/(?:cygdrive/|mnt/)?{})",parts[0],&parts[0][..1]);
        }else{parts.insert(0,String::new());}
        patterns.push(format!(r"(?i:{})",parts.join(r"[\\/]{1,2}")));
    }
    Ok(Regex::new(&patterns.join("|"))?)
}
fn contains_build_path(bytes:&[u8],re:&Regex)->bool{
    if re.is_match(&bytes.iter().copied().map(char::from).collect::<String>()){return true}
    for offset in 0..2.min(bytes.len()){
        let words=bytes[offset..].chunks_exact(2).map(|p|u16::from_le_bytes([p[0],p[1]]));
        if re.is_match(&char::decode_utf16(words).map(|c|c.unwrap_or(char::REPLACEMENT_CHARACTER)).collect::<String>()){return true}
    }
    false
}
pub fn has_path(bytes:&[u8],folders:&[String])->Result<bool>{
    Ok(contains_build_path(bytes,&build_path_regex(folders)?))
}
pub struct Output{pub exit:Option<i32>,pub stdout:Vec<u8>,pub stderr:String,pub timeout:bool}
impl Output{
    pub fn text(&self)->String{format!("{}\n{}",String::from_utf8_lossy(&self.stdout),self.stderr).replace("\r\n","\n").trim().to_owned()}
    pub fn success(&self)->Result<()>{require!(!self.timeout && self.exit==Some(0),"program failure {:?}: {}",self.exit,self.stderr);Ok(())}
    pub fn refused(&self,message:&str)->bool{!self.timeout&&self.exit.is_some_and(|n|n!=0)&&!message.is_empty()&&self.text().contains(message)}
}
pub fn capture(ctx:&Context,exe:&Path,args:&[String],seconds:u64)->Result<Output>{
    ordinary(exe)?;
    let stem=ctx.work.join(now().timestamp_nanos_opt().ok_or("clock")?.to_string());
    let stdout=stem.with_extension("stdout");let stderr=stem.with_extension("stderr");
    let start=Instant::now();
    let mut child=Command::new(exe).args(args).current_dir(&ctx.root).stdin(Stdio::null())
        .stdout(fs::File::create_new(&stdout)?).stderr(fs::File::create_new(&stderr)?).spawn()?;
    let mut timeout=false;
    let exit=loop{
        match child.try_wait(){
            Ok(Some(status))=>break status.code(),
            Ok(None) if start.elapsed()<Duration::from_secs(seconds)=>thread::sleep(Duration::from_millis(15)),
            event=>{let _=child.kill();child.wait()?;event?;timeout=true;break None}
        }
    };
    Ok(Output{exit,stdout:fs::read(stdout)?,stderr:String::from_utf8_lossy(&fs::read(stderr)?).into_owned(),timeout})
}
fn path(p:&Path)->String{p.to_string_lossy().into_owned()}
fn write_new(p:&Path,bytes:&[u8])->Result<()>{fs::File::create_new(p)?.write_all(bytes)?;Ok(())}
fn verify_worker(ctx:&Context,items:&[Product],worker:&Path,spec:&V)->Result<()> {
    let wire=(1..=16).map(|i|format!("V{i}")).chain((1..=35).map(|i|format!("R{i}"))).collect::<Vec<_>>();
    require!(read(ctx.root.join(consumers::CATALOG))?["wire"]==json!(wire),"frozen wire changed");
    let want=format!("CASES {}\n16 accepted, 35 refused, 35 recovered\nPASS  ABI v2 movement, permissions, malformed inputs and recovery",wire.join(" "));
    for p in items{
        let mut args=vec!["--check-addon".into(),p.profile.clone()];
        if p.profile!="direct"{args.push(path(&p.module));}
        args.push(path(&p.payload));
        let run=capture(ctx,worker,&args,600)?;
        run.success()?;
        require!(run.stderr.is_empty()&&run.text()==want,"worker verdict differs for {}",p.language);
        let mut bytes=fs::read(&p.payload)?;
        *bytes.first_mut().ok_or("empty payload")?^=255;
        let file=ctx.work.join(format!("damaged-{}",p.language));
        write_new(&file,&bytes)?;
        *args.last_mut().unwrap()=path(&file);
        let reason=if p.profile=="direct"{"magic header not detected"}else{"guest rejected payload"};
        require!(capture(ctx,worker,&args,600)?.refused(reason),"wrong damaged payload refusal for {}",p.language);
    }
    let luau=items.iter().find(|p|p.profile=="luau").ok_or("missing Luau")?;
    let src=fs::read_to_string(ctx.root.join("addons/luau/movement/shared/src/addon.luau"))?;
    require!(src.contains("steps + 1"),"wrong-reply fixture source changed");
    let input=ctx.work.join("wrong.luau");let output=ctx.work.join("wrong.luac");
    write_new(&input,src.replace("steps + 1","steps + 2").as_bytes())?;
    let compiler=Path::new(string(&ctx.request["paths"]["luauc"])?).join(format!("luau-compile{}",string(&ctx.request["suffix"])?));
    let run=capture(ctx,&compiler,&["--binary".into(),"-O2".into(),"-g0".into(),path(&input)],600)?;
    run.success()?;write_new(&output,&run.stdout)?;
    require!(capture(ctx,worker,&["--check-addon".into(),"luau".into(),path(&luau.module),path(&output)],600)?
        .refused(string(&spec["wrong_reply"])?),"wrong-reply refusal differs");
    Ok(())
}
fn binary(ctx:&Context,name:&str)->Result<PathBuf>{
    Ok(ctx.data.join("build/debug").join(format!("{name}{}",string(&ctx.request["suffix"])?)))
}
pub fn images(ctx:&Context,id:&str)->Result<V>{
    let program=match id{
        "startup-catalog"=>"wreckshop",
        "startup-worker"=>"wreckshop-worker",
        "validator-refuses"=>"wreckshop-dotnet-pack",
        _=>return Ok(json!({}))
    };
    Ok(json!({(program):digest(&binary(ctx,program)?)?}))
}
pub fn run(ctx:&Context,id:&str,spec:&V)->Result<V>{
    let list=read(ctx.root.join(REGISTRY).join("consumers.json"))?;
    let items=products(ctx)?;
    if let Some(n)=spec.get("products"){require!(n.as_u64()==Some(items.len() as u64),"product count");}
    let dotnet=items.iter().find(|p|p.profile=="dotnet").ok_or("missing dotnet")?;
    let mut observations=vec![];
    match id{
        "artifacts-current"=>for item in &items{observations.push(receipts::guest(ctx,item)?);},
        "exports-built"=>for item in &items{
            let kind=if item.profile=="luau"{"script"}else{&item.profile};
            require!(exports(&fs::read(&item.module)?,&list["Names"]["Exports"][kind])?,"exports differ for {}",item.language);
            observations.push(json!(item.language));
        },
        "no-build-paths"=>{
            let paths=items.iter().flat_map(|p|[&p.payload,&p.module]).collect::<BTreeSet<_>>();
            require!(spec["files"].as_u64()==Some(paths.len() as u64),"file coverage differs");
            let regex=build_path_regex(&folders(ctx))?;
            for p in paths{
                require!(!contains_build_path(&fs::read(p)?,&regex),"build path in {}",p.display());
                observations.push(json!(path(p)));
            }
        },
        "startup-catalog"=>{
            let exe=binary(ctx,"wreckshop")?;
            let rows=array(&ctx.inventory["Catalog"])?.iter().map(string).collect::<Result<Vec<_>>>()?;
            let output=capture(ctx,&exe,&["--catalog".into()],600)?;output.success()?;
            require!(rows.len() as u64==spec["rows"].as_u64().ok_or("catalog count")?&&output.text()==rows.join("\n"),"catalog differs");
            require!(capture(ctx,&exe,&["--catalog".into(),"movement-absent".into()],600)?.refused(string(&spec["absent"])?),"absent selector accepted");
            observations.push(json!(rows));
        },
        "startup-worker"=>{verify_worker(ctx,&items,&binary(ctx,"wreckshop-worker")?,spec)?;observations.push(json!(items.len()));},
        "adapter-bytes"=>{
            require!(spec["references"]==json!(["dotnet.wasm","addon.wrkd"]),"missing references");
            for (key,file) in [("dotnet.wasm",&dotnet.module),("addon.wrkd",&dotnet.payload)]{
                require!(matches(&fs::read(file)?,string(&list["Reference"][key])?),"changed {key} bytes");observations.push(json!(key));
            }
        },
        "validator-refuses"=>{
            let tool=binary(ctx,"wreckshop-dotnet-pack")?;
            let framework=Path::new(string(&ctx.request["paths"]["monowasi"])?).join("runtimes/wasi-wasm/lib/net11.0");
            ordinary(&framework)?;
            let validate=|file:&Path|capture(ctx,&tool,&["check-image".into(),path(file),path(&framework)],600);
            validate(&dotnet.module)?.success()?;
            let bytes=fs::read(&dotnet.module)?;
            let symbol=string(&list["Names"]["Symbol"])?;
            for item in array(&list["BadModules"])?{
                let name=string(&item["Id"])?;safe(name)?;
                let file=ctx.work.join(format!("{name}.wasm"));
                write_new(&file,&damage(&bytes,item,symbol)?)?;
                require!(validate(&file)?.refused(&string(&item["Message"])?.replace("{Symbol}",symbol)),"wrong refusal for {name}");
                observations.push(json!(name));
            }
            require!(observations.len()==7&&json!(observations)==spec["bad_modules"],"missing corruption case");
        },
        _=>return Err("unknown built case".into())
    }
    Ok(json!(observations))
}
