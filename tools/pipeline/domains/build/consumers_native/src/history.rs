use super::*;
pub const TREES:[&str;3]=["logs","testing","validation"];
pub fn stamp(name:&str)->Result<(NaiveDateTime,u64,String)> {
    static FORMAT:std::sync::OnceLock<Regex>=std::sync::OnceLock::new();
    let re=FORMAT.get_or_init(||Regex::new(r"^(?:(\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d)(?:_(\d{2,}))?|(\d{4}-\d\d-\d\dT\d\d-\d\d-\d\d\.\d{3}Z)-[a-f0-9]{8})(?:-([a-z0-9]+(?:-[a-z0-9]+)*))?$").unwrap());
    let cap=re.captures(name).ok_or("unknown run name")?;
    let time=if let Some(s)=cap.get(1) {
        NaiveDateTime::parse_from_str(s.as_str(),"%Y-%m-%d_%H-%M-%S")?
    } else {NaiveDateTime::parse_from_str(&cap[3],"%Y-%m-%dT%H-%M-%S%.3fZ")?};
    let seq=cap.get(2).map(|s|s.as_str()).unwrap_or("1").parse()?;
    let label=cap.get(4).map(|s|s.as_str()).unwrap_or("");
    require!(label.len()<=40 && seq>=1,"invalid run suffix");
    Ok((time,seq,label.into()))
}
pub(super) fn allowed(inv:&V,subject:&str)->bool {
    [("Subjects","Id"),("Packages","Path")].iter().any(|&(rows,key)|
        inv[rows].as_array().is_some_and(|items|items.iter().any(|row|row["State"]=="current" && row[key]==subject)))
}
pub fn claim(data:&Path,subjects:&[&str],time:&str,label:&str)->Result<String> {
    let folder=data.join("tmp/run-claims");
    directory(&folder)?;
    require!(!subjects.is_empty(),"no subjects to reserve");
    for s in subjects {safe(s)?}
    for sequence in 1..=u32::MAX {
        let mut name=time.to_owned();
        if sequence>1 {name.push_str(&format!("_{sequence:02}"))}
        if !label.is_empty(){name.push('-'); name.push_str(label)}
        let (_,n,l)=stamp(&name)?;
        require!(time.len()==19 && n==u64::from(sequence) && l==label,"invalid claim");
        let mut exists=false;
        for subject in subjects {
            for tree in TREES {
                if data.join(tree).join(subject).join(&name).try_exists()? {exists=true}
            }
        }
        if exists {continue}
        match fs::File::create_new(folder.join(&name)) {
            Ok(mut owner)=>{
                serde_json::to_writer(&mut owner,&json!({"run":name,"subjects":subjects}))?;
                owner.sync_all()?;
                return Ok(name)
            },
            Err(e) if e.kind()==std::io::ErrorKind::AlreadyExists=>continue,
            Err(e)=>return Err(e.into())
        }
    }
    Err("run sequence exhausted".into())
}
type Attempt=((NaiveDateTime,u64,String),String);
fn attempts(data:&Path,subject:&str)->Result<BTreeSet<Attempt>> {
    safe(subject)?;
    let mut attempts=BTreeSet::new();
    for tree in TREES {
        let folder=data.join(tree).join(subject);
        if !folder.try_exists()? {continue}
        ordinary(&folder)?;
        for item in fs::read_dir(folder)? {
            let p=item?.path(); ordinary(&p)?;
            if p.is_dir(){
                let name=p.file_name().ok_or("empty filename")?.to_str().ok_or("invalid run name")?.to_owned();
                attempts.insert((stamp(&name)?,name));
            }
        }
    }
    Ok(attempts)
}
pub fn latest(data:&Path,subject:&str)->Result<String> {
    let mut attempts=attempts(data,subject)?;
    let ((time,seq,label),name)=attempts.pop_last().ok_or("no prior attempt")?;
    require!(!attempts.iter().any(|((t,n,l),_)|*t==time && (*n==seq||*l!=label)),"ambiguous newest attempt");
    Ok(name)
}
pub fn timestamp(value:&V)->Result<DateTime<Utc>> {
    static FORMAT:std::sync::OnceLock<Regex>=std::sync::OnceLock::new();
    let re=FORMAT.get_or_init(||Regex::new(r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,7})?(?:Z|[+-]\d\d:\d\d)$").unwrap());
    require!(re.is_match(string(value)?),"invalid timestamp");
    Ok(DateTime::parse_from_rfc3339(string(value)?)?.with_timezone(&Utc))
}
pub fn save(data:&Path,v:V)->Result<V>{
    save_record(data,v,None)
}
fn save_record(data:&Path,mut v:V,selected:Option<&Context>)->Result<V>{
    let subject=string(&v["subject"])?.to_owned(); safe(&subject)?;
    let run=string(&v["run"])?.to_owned(); stamp(&run)?;
    let code=v["exitCode"].as_i64();
    let mut error=None;
    if matches!(v["result"].as_str(),Some("pass"|"listed")) {
        if code!=Some(0) {error=Some("success requires integer zero".to_owned())}
        for key in ["source","command","platform","startedAt"] {
            if v[key].is_null() {error=Some(format!("missing field {key}"))}
        }
        if v.get("required").is_some_and(|v|!v.is_array()){error=Some("malformed build requirements".to_owned());}
        if let Some(fields)=v["required"].as_array() {
            for field in fields {
                let name=string(field)?;
                let value=&v["build"][name];
                let bad=|x:&V|x.as_str().is_none_or(|s|s.trim().is_empty()||s.starts_with("missing:"));
                if value.as_object().map(|m|m.is_empty()||m.values().any(bad)).unwrap_or_else(||bad(value)){
                    error=Some(format!("missing build.{name}"))
                }
            }
        }
    }
    if let Some(msg)=error { v["result"]=json!("fail");v["error"]=json!(msg) }
    if v["result"]=="fail" && matches!(code,Some(130|-1073741510)){v["result"]=json!("interrupted")}
    if !matches!(v["result"].as_str(),Some("pass"|"listed")) && code==Some(0){v["exitCode"]=json!(1)}
    let finish=now();
    v["finishedAt"]=json!(finish.to_rfc3339_opts(chrono::SecondsFormat::Micros,true));
    v["durationSeconds"]=json!((finish-timestamp(&v["startedAt"])?).num_milliseconds() as f64/1000.0);
    let claim=data.join("tmp/run-claims").join(&run);
    let reservation:V=serde_json::from_reader(private_file(&claim)?)?;
    require!(reservation["run"]==run&&array(&reservation["subjects"])?.iter().any(|s|s==subject.as_str())&&
        stamp(&run)?.0==timestamp(&v["startedAt"])?.naive_utc().with_nanosecond(0).ok_or("bad start")?,
        "receipt needs a matching active claim");
    let dir=data.join("validation").join(subject).join(run);
    directory(&dir)?;
    let path=dir.join("result.json");
    let guard=fs::File::create_new(dir.join("receipt.claim"))?;
    require!(!path.try_exists()?,"receipt already exists");
    require!(serde_json::from_reader::<_,V>(private_file(&claim)?)?==reservation,"claim changed before publication");
    if let Some(ctx)=selected {slot::active(ctx)?;}
    publish(&path,&v)?;
    drop(guard);
    Ok(v)
}
fn entries(path:&Path,out:&mut Vec<PathBuf>)->Result<()>{
    ordinary(path)?;
    if path.is_dir() {for e in fs::read_dir(path)? {entries(&e?.path(),out)?}}
    out.push(path.to_owned());
    Ok(())
}
pub fn owner(v:&V)->Result<()> {
    if slot::primary(){
        require!(v.get("validationSlot").is_none()&&v.get("validationJob").is_none(),"foreign selected receipt");
    }else{
        require!(v["validationSlot"]==env::var("WRECKSHOP_VALIDATION_SLOT")?&&
            v["validationJob"]==env::var("WRECKSHOP_VALIDATION_JOB")?,"receipt belongs to another validation job");
    }
    Ok(())
}
fn terminal(path:&Path,s:&str,n:&str)->Result<(DateTime<Utc>,bool,String)> {
    let file=path.join("result.json"); ordinary(&file)?;
    let bytes=fs::read(file)?;
    let v:V=serde_json::from_slice(&bytes)?;
    owner(&v)?;
    let finished=timestamp(&v["finishedAt"])?;
    require!(v["subject"]==s && v["run"]==n && finished.naive_utc()>=stamp(n)?.0 && finished<=now() &&
        matches!(v["result"].as_str(),Some("pass"|"listed"|"fail"|"blocked")),"not a matching terminal receipt");
    require!(v.get("listOnly").is_none_or(V::is_boolean),"invalid list marker");
    Ok((finished,v["listOnly"]==true,sha(bytes)))
}
fn prune(data:&Path,subject:&str,name:&str,receipt:&str)->Result<usize>{
    let mut plan=Vec::new();
    for tree in TREES {
        let path=data.join(tree).join(subject).join(name);
        if !path.try_exists()? {continue}
        ordinary(&path)?;
        require!(path.is_dir(),"not a mirror");
        let mut files=Vec::new(); entries(&path,&mut files)?;
        plan.push((path,files));
    }
    require!(terminal(&data.join("validation").join(subject).join(name),subject,name)?.2==receipt,"receipt changed");
    for (path,files) in &plan {
        let mut current=Vec::new(); entries(path,&mut current)?;
        require!(current==*files,"mirror changed");
        for entry in files {
            ordinary(entry)?;
            if entry.is_dir(){fs::remove_dir(entry)?} else {fs::remove_file(entry)?}
        }
    }
    Ok(plan.len())
}
// A timeout alone never releases a writer. Preserve incomplete, legacy and
// unfamiliar claims, even if a different subject already published a result.
fn completed_claim(ctx:&Context,data:&Path,path:&Path,name:&str,subjects:&[&str])->Result<()> {
    let claim:V=serde_json::from_reader(private_file(path)?)?;
    let expected=array(&claim["subjects"])?;
    require!(claim["run"]==name&&!expected.is_empty(),"missing claim owner");
    for row in expected {
        let subject=string(row)?;
        safe(subject)?;
        require!(subjects.contains(&subject)&&allowed(&ctx.inventory,subject),"unrelated claim");
        terminal(&data.join("validation").join(subject).join(name),subject,name)?;
    }
    require!(serde_json::from_reader::<_,V>(private_file(path)?)?==claim,"claim changed");
    Ok(())
}

pub fn retain(ctx:&Context,data:&Path,subjects:&[&str],current:&str,keep:usize)->Result<V>{
    require!(keep>0 && keep<=i32::MAX as usize,"invalid retention count");
    stamp(current)?;
    ordinary(data)?;
    require!(data==ctx.data || (data.starts_with(&ctx.work)&&data==ctx.work.join("history")),"not owned data");
    let (mut removed,mut dirs,mut skipped,mut claims)=(0,0,0,0);
    let home=data.join("tmp/run-claims");
    if home.try_exists()? {
        ordinary(&home)?;
        for e in fs::read_dir(home)? {
            let p=e?.path();
            let name=p.file_name().and_then(|s|s.to_str()).unwrap_or("");
            if name==current || stamp(name).is_err() || ordinary(&p).is_err() || !p.is_file() {continue}
            if p.metadata()?.modified()? < SystemTime::now()-Duration::from_secs(86400) &&
                completed_claim(ctx,data,&p,name,subjects).is_ok() {
                slot::active(ctx)?;
                fs::remove_file(p)?;claims+=1;
            }
        }
    }
    for s in subjects.iter().copied().collect::<BTreeSet<_>>() {
        if !allowed(&ctx.inventory,s) {skipped+=1;continue}
        safe(s)?;
        let base=data.join("validation").join(s);
        if !base.try_exists()? {continue}
        ordinary(&base)?;
        let Ok(mut all)=attempts(data,s) else {skipped+=1;continue};
        let Some(((time,seq,label),newest))=all.pop_last() else {continue};
        let ambiguous=all.iter().any(|((t,n,l),_)|*t==time&&(*n==seq||*l!=label));
        let mut completed=[Vec::new(),Vec::new()];
        for e in fs::read_dir(&base)? {
            let p=e?.path();
            let name=p.file_name().and_then(|n|n.to_str()).unwrap_or("");
            let Ok((start,sequence,_))=stamp(name) else {continue};
            match terminal(&p,s,name) {
                Ok((_,list,digest))=>completed[usize::from(list)].push((start,sequence,name.to_owned(),digest)),
                Err(_)=>skipped+=1,
            }
        }
        for list in &mut completed {
            list.sort();
            for (start,_,name,digest) in list.iter().rev().skip(keep) {
                if name==current || name==&newest || (ambiguous&&*start==time) {continue}
                slot::active(ctx)?;
                match prune(data,s,name,digest) {
                    Ok(n)=>{removed+=1;dirs+=n},
                    Err(e)=>{eprintln!("retained {s}/{name}: {e}");skipped+=1}
                }
            }
        }
    }
    Ok(json!({"removed":removed,"folders":dirs,"skipped":skipped,"claims":claims}))
}
pub fn timed_retention(ctx: &Context, data: &Path, subjects: &[&str], current: &str, keep: usize) -> Result<V> {
    let start = Instant::now();
    let mut result = retain(ctx, data, subjects, current, keep)?;
    result["elapsedMicros"] = json!(u64::try_from(start.elapsed().as_micros())?);
    result["run"] = json!(current);
    result["subjects"] = json!(subjects);
    Ok(result)
}

pub fn command(ctx:&Context,id:&str,spec:&V)->Result<V>{
    slot::active(ctx)?;
    if id=="receipt" {
        require!(allowed(&ctx.inventory,string(&spec["subject"])?),"unknown subject");
        if !slot::primary()&&matches!(spec["subject"].as_str(),Some("workspace/build"|"workspace/test"))
            &&matches!(spec["result"].as_str(),Some("pass"|"listed")) {
            let checked=slot::workspace_receipt(ctx,spec);
            // Never save even a failure if the job has lost its slot. A rejected
            // pass in a still-active job must leave terminal failure evidence.
            slot::active(ctx)?;
            if let Err(error)=checked {
                let mut rejected=spec.clone();
                rejected["result"]=json!("fail");
                rejected["exitCode"]=json!(1);
                rejected["error"]=json!(format!("selected workspace receipt rejected: {error}"));
                return save_record(&ctx.data,rejected,Some(ctx))
            }
            return save_record(&ctx.data,spec.clone(),Some(ctx))
        }
        return save(&ctx.data,spec.clone())
    }
    if id=="stale" {return receipts::stale(ctx)}
    let subjects=array(&spec["subjects"])?.iter().map(string).collect::<Result<Vec<_>>>()?;
    match id {
        "claim"=> {
            require!(subjects.iter().all(|s|allowed(&ctx.inventory,s)),"unknown subject");
            let at=now();
            let name=claim(&ctx.data,&subjects,&at.format("%Y-%m-%d_%H-%M-%S").to_string(),spec["label"].as_str().unwrap_or(""))?;
            Ok(json!({"run":name,"startedAt":at.to_rfc3339_opts(chrono::SecondsFormat::Micros,true)}))
        }
        "retain"=>timed_retention(ctx,&ctx.data,&subjects,string(&spec["current"])?,match spec.get("keep"){
            Some(v)=>v.as_u64().ok_or("invalid keep")?.try_into()?,None=>5}),
        _=>Err("unknown history request".into())
    }
}
