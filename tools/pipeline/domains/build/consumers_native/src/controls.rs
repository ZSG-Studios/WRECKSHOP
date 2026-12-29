use super::*;
use consumers::{Snapshot,TABLE};
fn strings(v:&V)->Result<Vec<&str>>{array(v)?.iter().map(string).collect()}
fn mutate(s:&mut Snapshot,op:&V)->Result<()>{
    let key=string(&op[0])?;
    let arg=|i:usize|string(&op[i]);
    match key{
        "set"=>*s.list.pointer_mut(arg(1)?).ok_or("missing target")?=op[2].clone(),
        "field"=>s.list.pointer_mut(arg(1)?).ok_or("missing row")?[arg(2)?]=op[3].clone(),
        "add"=>s.list.pointer_mut(arg(1)?).and_then(V::as_array_mut).ok_or("bad array")?.push(op[2].clone()),
        "remove"=>{
            let (p,k)=arg(1)?.rsplit_once('/').ok_or("invalid pointer")?;
            let parent=s.list.pointer_mut(p).ok_or("missing parent")?;
            if let Some(items)=parent.as_array_mut(){
                let index=k.parse::<usize>()?;require!(index<items.len(),"wrong index");items.remove(index);
            }else{parent.as_object_mut().ok_or("not a row")?.remove(k).ok_or("field absent")?;}
        },
        "put"=>{require!(s.files.insert(arg(1)?.into(),arg(2)?.into()).is_none(),"file already present");},
        "append"=>s.files.get_mut(arg(1)?).ok_or("missing append target")?.push_str(&format!("\n{}",arg(2)?)),
        "delete"=>{s.files.remove(arg(1)?).ok_or("missing deletion target")?;},
        "replace"|"regex"=>{
            let value=s.files.get_mut(arg(1)?).ok_or("no file to edit")?;
            let changed=if key=="regex"{Regex::new(arg(2)?)?.replace_all(value.as_str(),arg(3)?).into_owned()}else{value.replace(arg(2)?,arg(3)?)};
            require!(changed!=*value,"edit no longer applies to {}",arg(1)?);
            *value=changed;
        },
        "rename"=>{
            for (path,src) in &mut s.files{
                if !["markdowns/","documents/","tools/tests/"].iter().any(|p|path.starts_with(p))&&!path.ends_with(".md"){
                    *src=src.replace(arg(1)?,arg(2)?);
                }
            }
        },
        "register"=>{
            let rows=s.frozen["Rows"].as_array_mut().ok_or("missing frozen rows")?;
            let source=string(&rows[0])?.split(';').nth(2).ok_or("bad fixture")?.to_owned();
            let table=s.files.get_mut(TABLE).ok_or("missing register")?;
            let line=table.lines().find(|l|l.starts_with("| E")&&l.contains(&source)).ok_or("missing fixture line")?.to_owned();
            let changed=match arg(1)?{
                "both"=>{rows.remove(0);String::new()},
                "remove"=>String::new(),
                "duplicate"=>format!("{line}\n{line}"),
                "edit"=>line.replace(arg(2)?,arg(3)?),
                _=>return Err("bad register fixture".into())
            };
            require!(line!=changed,"register edit did nothing");
            *table=table.replacen(&line,&changed,1);
        },
        "repeat"|"omit-group"|"copy"|"all"=>{
            let rows=s.list["Scenarios"].as_array_mut().ok_or("missing cases")?;
            let index=|i:usize|op[i].as_u64().map(|x|x as usize).ok_or("missing index");
            match key{
                "repeat"=>rows.push(rows[index(1)?].clone()),
                "omit-group"=>rows.retain(|v|v["Name"]!=op[1]),
                "copy"=>for key in strings(&op[3])?{rows[index(2)?][key]=rows[index(1)?][key].clone();},
                _=>for row in rows{for k in strings(&op[1])?{row[k]=op[2].clone();}}
            }
        },
        _=>return Err(format!("unknown mutation {key}").into())
    }
    Ok(())
}
fn exercise(ctx:&Context,id:&str,spec:&V)->Result<V>{
    let mut s=Snapshot::load(ctx)?;
    if let Some(items)=spec.get("damage"){
        let bytes=b"\0asm\x01\0\0\0\x07\x0a\x01\x06memory\x02\0";
        for name in strings(items)?{
            let row=array(&s.list["BadModules"])?.iter().find(|v|v["Id"]==name).ok_or("missing damage mutation")?;
            built::damage(bytes,row,string(&s.list["Names"]["Symbol"])?)?;
        }
    }
    for change in array(&spec["changes"])?{
        if change[0]=="put"&&change[1]=="new-source.txt"{
            let before=s.files.keys().map(String::as_str).collect::<BTreeSet<_>>();
            for subject in strings(&spec["stale"])?{
                require!(!receipts::drift(subject,&before,&before)?,"unchanged checkout marked stale");
                let mut after=before.clone();after.insert(string(&change[1])?);
                require!(receipts::drift(subject,&before,&after)?,"new checkout file was ignored");
            }
        }
        mutate(&mut s,change)?;
    }
    let actual=s.findings()?;
    let expected=strings(&spec["expect"])?.into_iter().map(str::to_owned).collect::<BTreeSet<_>>();
    require!(if spec["contains"]==true{expected.is_subset(&actual)}else{expected==actual},
        "{id} expected {expected:?}, observed {actual:?}");
    require!(!expected.is_empty()||id=="positive-control","empty negative check");
    Ok(json!(actual))
}
fn module(names:&V)->Result<Vec<u8>>{
    fn leb(mut n:usize,out:&mut Vec<u8>){while n>127{out.push(n as u8|128);n>>=7}out.push(n as u8)}
    let names=strings(names)?;
    let mut section=Vec::new();leb(names.len(),&mut section);
    for name in names{
        leb(name.len(),&mut section);section.extend_from_slice(name.as_bytes());section.extend_from_slice(&[if name=="memory"{2}else{0},0]);
    }
    let mut result=b"\0asm\x01\0\0\0\x07".to_vec();leb(section.len(),&mut result);result.extend(section);Ok(result)
}
fn paths(ctx:&Context,spec:&V)->Result<()>{
    let folders=if let Some(folder)=spec["folder"].as_str(){vec![folder.to_owned()]}else{built::folders(ctx)};
    let flags=match spec.get("flags"){Some(v)=>strings(v)?,None=>vec![""]};
    for bad in strings(&spec["bad"])?{
        for flag in &flags{
            let plant=format!("\0asm\0\0{flag}{bad}\0");
            require!(built::has_path(plant.as_bytes(),&folders)?,"missed {flag}{bad}");
            for odd in 0..=1 {
                let mut wide=vec![1;odd];
                wide.extend(plant.encode_utf16().flat_map(u16::to_le_bytes));
                require!(built::has_path(&wide,&folders)?,"missed wide {flag}{bad}");
            }
        }
    }
    for clean in strings(&spec["clean"])?{require!(!built::has_path(format!("\0{clean}\0").as_bytes(),&folders)?,"false positive {clean}");}
    if spec["real"]==true||spec["msys"]==true{
        let real=built::folders(ctx);
        for folder in &real{
            let mut p=folder.replace('\\',"/");
            if spec["msys"]==true&&p.as_bytes().get(1)==Some(&b':'){p=format!("/{}{}",&p[..1].to_lowercase(),&p[2..]);}
            require!(built::has_path(p.as_bytes(),&real)?,"real path omitted");
        }
    }
    Ok(())
}
pub fn run(ctx:&Context,id:&str,spec:&V)->Result<V>{
    let cases=array(&ctx.inventory["Suites"])?.iter().find(|s|s["Id"]=="consumers").ok_or("missing registry")?;
    require!(array(&cases["Cases"])?.iter().any(|name|name==id),"unknown case");
    if let Some(variants)=spec.get("variants"){
        let rows=array(variants)?;require!(!rows.is_empty(),"no variants");
        return Ok(json!(rows.iter().map(|v|exercise(ctx,id,v)).collect::<Result<Vec<_>>>()?))
    }
    if spec.get("changes").is_some(){return exercise(ctx,id,spec)}
    let mut list=read(ctx.root.join(REGISTRY).join("consumers.json"))?;
    match id{
        "fault-18-unprefixed-export"|"fault-19-retired-export"|"fault-20-no-memory"|"built-export-extra"=>{
            let profiles=&list["Names"]["Exports"];
            for kind in strings(&spec["accept"])?{require!(built::exports(&module(&profiles[kind])?,&profiles[kind])?,"positive module rejected");}
            require!(!built::exports(&module(&spec["reject"])?,&profiles[string(&spec["profile"])?])?,"unexpected export set accepted");
        },
        "built-bytes-differ"=>{
            let bytes:Vec<u8>=serde_json::from_value(spec["bytes"].clone())?;
            let changed:Vec<u8>=serde_json::from_value(spec["bad"].clone())?;
            let hash=string(&spec["hash"])?;
            require!(built::matches(&bytes,hash)&&!built::matches(&bytes,"")&&!built::matches(&changed,hash),"byte comparison failed");
        },
        "open-work"=>{
            let mut want=strings(&spec["rewrites"])?.iter().map(|v|format!("rewrite replaced: {v}")).collect::<Vec<_>>();
            want.extend(strings(&spec["checks"])?.iter().map(|v|format!("not run: {v}")));
            for row in list["Heavy"].as_array_mut().ok_or("bad checks")?{row["State"]=json!("not run");row.as_object_mut().unwrap().remove("Result");}
            for row in list["Adapters"].as_array_mut().ok_or("bad adapters")?.iter_mut().filter(|r|r["Decision"]=="rewrite"){row["State"]=json!("replaced");row.as_object_mut().unwrap().remove("Result");}
            require!(consumers::open(&list)?==want,"replaced work disappeared");
            list["Adapters"][7]["State"]=json!("pending");
            want[1]=want[1].replace("replaced","pending");
            require!(consumers::open(&list)?==want,"pending work disappeared");
        },
        "hung-program"|"refusal-reason"=>{
            let seconds=spec["seconds"].as_u64().unwrap_or(10);
            let modes=if id=="hung-program"{vec![string(&spec["mode"])?]}else{strings(&spec["modes"])?};
            for mode in modes{
                let output=built::capture(ctx,&env::current_exe()?,&["refusal-fixture".into(),mode.into()],seconds)?;
                require!(output.timeout==(mode=="hung")&&output.refused(string(&spec["message"])?)==(mode=="reason")
                    &&(output.exit==Some(0))==(mode=="pass"),"bad refusal classification {mode}");
            }
        },
        "build-path-planted"|"real-folder-planted"|"real-folder-msys"=>paths(ctx,spec)?,
        "commented-powershell"=>{
            let text=consumers::code("probe.ps1",string(&spec["source"])?);
            require!(!text.contains(string(&spec["absent"])?)&&strings(&spec["kept"])?.iter().all(|k|text.contains(k)),"comment handling changed");
        },
        "revision-setting-commented"=>{
            let setting=string(&spec["setting"])?;
            let src=fs::read_to_string(ctx.root.join(string(&spec["file"])?))?;
            require!(consumers::revision(&src),"revision attribute missing");
            for invalid in strings(&spec["invalid"])?{
                require!(!consumers::revision(&src.replace(setting,&invalid.replace("$setting",setting))),"invalid setting accepted");
            }
        },
        "retired-consumer-named"=>{
            for name in strings(&spec["reject"])?{require!(consumers::retired(&format!("'{name}'")),"retired name accepted");}
            for name in strings(&spec["accept"])?{require!(!consumers::retired(name),"unrelated name rejected");}
        },
        "retired-language-target"=>{
            let catalog=read(ctx.root.join(consumers::CATALOG))?;
            for key in strings(&spec["lists"])?{
                for name in strings(&spec["reject"])?{
                    let mut values=if key=="Targets"{array(&catalog[key])?.iter().map(|x|x["Id"].clone()).collect()}else{array(&ctx.inventory[key])?.to_vec()};
                    values.insert(0,json!(name));
                    require!(values.iter().filter(|x|consumers::retired_language(x.as_str().unwrap_or(""))).count()==1,"retired language target escaped");
                }
            }
        },
        "result-current"|"result-name"|"failed-receipt"=>return receipts::controls(ctx,id,spec),
        _=>return Err(format!("no assertion for {id}").into())
    }
    Ok(json!({"verified":id}))
}
