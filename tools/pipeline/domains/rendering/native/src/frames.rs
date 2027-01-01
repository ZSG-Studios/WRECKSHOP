//! Offline join of launcher, process, capture and the original PNG.
//! A successful join always retains its human inspection requirement.
use anyhow::{Result,Context,bail,ensure};
use serde_json::{Value as V,json};
use std::{path::{Path,PathBuf}, fs, io::{BufRead,BufReader}, cell::RefCell, collections::BTreeMap};
use crate::strict::{self,text,number as n};

mod collection;
mod control;
mod scene;
mod pixels;
mod fixtures;
use scene::{option,release,queued,one,digits};

struct Snapshot{
    control:bool, log:Vec<V>, trace:PathBuf, header:V, directory:PathBuf, report:V,
    samples:Option<BTreeMap<u64,V>>, images:BTreeMap<String,V>,
}
thread_local!{
    static LOADED:RefCell<BTreeMap<(PathBuf,String),Snapshot>>=RefCell::new(BTreeMap::new());
}

pub fn check_inputs(inputs:&V,req:&V)->Result<()>{
    for (key,value) in inputs.as_object().context("Expected frame inputs")? {
        ensure!(matches!(key.as_str(),"Role"|"ValidationDirectory"|"BlankValidationDirectory"|"ControlValidationDirectory")
            && value.as_str().is_some_and(|s|!s.trim().is_empty()), "Invalid rendering-frames input {key}");
    }
    if let Some(role)=inputs["Role"].as_str(){
        let focused=req["scope"]=="case";
        match req["cases"][0]["id"].as_str() {
            Some("held-frame-pair") if focused=>ensure!(role=="A","Held frame review requires original A"),
            Some("blank-window") if focused=>ensure!(role=="Blank","Blank review requires Blank role"),
            _=>ensure!(matches!(role,"A"|"B"|"BClean"|"BCrash"),"Invalid client role"),
        }
    }
    Ok(())
}

fn log_rows(reader:impl BufRead,control:bool,stderr:bool)->Result<Vec<V>>{
    let mut rows=vec![];
    let ansi=regex::Regex::new(r"\x1b\[[0-9;]*m")?;
    let config = regex::Regex::new(
        r"^\S+ DEBUG wgpu_core::instance: configuring surface with SurfaceConfiguration \{ .*\bwidth: ([1-9][0-9]*), height: ([1-9][0-9]*), present_mode: ([A-Za-z]+), .*\}$",
    )?;
    let surface_failure = regex::Regex::new(
        r"(?i)Surface::configure|ConfigureSurfaceError|surface configuration failed|wgpu error: Validation Error|Failed to configure .*surface|Failed to acquire .*swap.?chain|SurfaceError::",
    )?;
    for (index,line) in reader.lines().enumerate(){
        let line=line?;
        if stderr{
            let plain=ansi.replace_all(&line,"");
            if control {
                if surface_failure.is_match(&plain) {
                    rows.push(json!({"producer":"surface-failure","line":index+1,"stderr":true}));
                }
                if let Some(join) = plain.strip_prefix("wreckshop::client::rendering::frame_control: ")
                    .filter(|row| row.starts_with("client_frame_control_surface_join "))
                {
                    rows.push(scene::parse(join,index+1,true)?);
                } else if plain.ends_with("wgpu_hal::vulkan::swapchain::dxgi: Vulkan swapchain kind: Native") {
                    rows.push(json!({"producer":"native-swapchain","line":index+1}));
                } else if plain.contains("wgpu_hal::vulkan::swapchain::dxgi: Configured DXGI interop swapchain: ") {
                    rows.push(json!({"producer":"dxgi-swapchain","line":index+1}));
                } else if let Some((_, adapter)) = plain.split_once("wgpu_core::instance: Request adapter result AdapterInfo {") {
                    let (_, fields) = adapter.rsplit_once(", backend: ").context("Missing selected adapter backend")?;
                    let (backend, _) = fields.split_once(',').context("Malformed selected adapter backend")?;
                    rows.push(json!({"producer":"selected-adapter","line":index+1,"backend":backend}));
                } else if plain.contains("wgpu_core::instance: configuring surface with ") {
                    let fields = config.captures(&plain).context("Malformed original surface configuration")?;
                    rows.push(json!({"producer":"surface-configuration","line":index+1,
                        "width":&fields[1],"height":&fields[2],"mode":&fields[3]}));
                }
            }
            if let Some((prefix,last))=plain.rsplit_once("client_frame_readback_error kind=control-") {
                if prefix.is_empty() || prefix.ends_with(char::is_whitespace){
                    rows.push(scene::parse(&format!("client_frame_readback_error kind=control-{last}"),index+1,true)?);
                }
            }
            continue;
        }
        let Some((producer,_))=line.split_once(' ') else {continue};
        if matches!(producer,"client_frame_readback"|"client_render_extraction"|"client_observation"|"client_frame_pose"|
            "client_cue"|"client_frame_readback_request"|"client_frame_readback_view_loss"|"client_viewport_transition") || (control && matches!(producer,
            "client_frame_control_sample"|"client_frame_control_hold"|"client_frame_readback_error"|
            "client_frame_control_candidate"|"client_frame_control_search"|"client_frame_control_stall_render_complete"|
            "client_frame_control_surface"|"client_frame_control_cadence"|"client_frame_control_swapchain")){
            let parsed=scene::parse(&line,index+1,false)?;
            if producer=="client_frame_control_candidate" {text(&parsed,"pair")?;}
            rows.push(parsed);
        }
    }
    Ok(rows)
}

fn image_matches(path:&Path,sha:&V)->bool{
    path.symlink_metadata().is_ok_and(|metadata| metadata.file_type().is_file())
        && fs::read(path).is_ok_and(|bytes|*sha==strict::digest(&bytes))
}

fn viewport_transitions(log: &[V]) -> Vec<&V> {
    let mut retained = Vec::with_capacity(2);
    let mut prior = None;
    for phase in ["lost", "recovered"] {
        let Ok(row) = one(log, "client_viewport_transition", |row| row["phase"] == phase) else {
            break;
        };
        let frame = &row["bevy_frame"];
        let Some(frame_id) = frame.as_str().and_then(|id| digits(id).ok()).filter(|id| *id > 0) else {
            break;
        };
        let Ok(extraction) = one(log, "client_render_extraction", |scene| &scene["bevy_frame"] == frame) else {
            break;
        };
        let Ok(pf1) = text(extraction, "pf1_frame").and_then(option) else { break };
        let Ok(status) = text(extraction, "pf1_status") else { break };
        let pf1_matches = match pf1 {
            Some(id) => row["pf1"] == format!("Some(({id}, {status:?}))"),
            None => status == "unavailable" && row["pf1"] == "None",
        };
        let Some((line, extraction_line)) = row["line"].as_u64().zip(extraction["line"].as_u64())
            else { break };
        if extraction["screen"] != "Movement" || extraction["epoch"] != row["epoch"]
            || extraction["confirmed_tick"] != row["confirmed_tick"] || !pf1_matches
            || line >= extraction_line
            || prior.is_some_and(|(prior_frame, prior_extraction)| {
                frame_id <= prior_frame || line <= prior_extraction
            })
        {
            break;
        }
        retained.push(row);
        prior = Some((frame_id, extraction_line));
    }
    retained
}

fn contact_identity(movement:&V, contact:&V)->Result<()>{
    let (before,after)=(&movement["state"],&contact["state"]);
    ensure!(n(before,"epoch")?==n(after,"epoch")? && text(before,"bodyId")?==text(after,"bodyId")?
        && n(before,"tick")?<=n(after,"tick")?, "Contact is not from the same Movement body, epoch and tick order");
    let movement_sha = text(&movement["pixels"], "sha256")?;
    let contact_sha = text(&contact["pixels"], "sha256")?;
    ensure!(movement_sha != contact_sha, "Contact reuses the Movement PNG bytes");
    if movement.get("pf1Frame").is_some() || contact.get("pf1Frame").is_some() {
        ensure!(n(movement,"pf1Frame")?<n(contact,"pf1Frame")?, "Contact PF1 frame did not advance");
    }
    Ok(())
}

impl Snapshot{
    fn load(validation:&Path,role:&str)->Result<Self>{
        if validation.parent().is_some_and(|p| p.ends_with(".data/validation/launch")) {
            return collection::load(validation,role);
        }
        let run=validation.file_name().and_then(|s|s.to_str()).context("No validation run name")?;
        let data=validation.ancestors().nth(5).context("No launcher tree")?;
        let subject=Path::new("experiences/movement/multiplayer").join(run);
        ensure!(data.file_name().is_some_and(|s|s==".data") && validation==data.join("validation").join(&subject),
            "Use the exact launcher validation run directory");
        // Captures of a run that did not pass are not evidence.
        crate::run_result::passed(validation)?;
        let logs=data.join("logs").join(&subject);
        let testing=data.join("testing").join(&subject);
        let blank=role=="Blank";
        let receipt=strict::file(&validation.join(if blank{"blank-process.json"}else{"launcher.json"}))?;
        let record=if blank{
            json!({"identity":receipt["process"],"pid":receipt["pid"],"frameDirectory":receipt["frameDirectory"],
                "log":"blank-client.log","trace":"blank-client.trace.jsonl"})
        }else{
            let mut processes=receipt["processes"].as_array().context("No launcher processes")?.iter().filter(|v|v["role"]==role);
            let proc=processes.next().context("Missing launcher role")?;
            ensure!(processes.next().is_none() && proc["identity"]==receipt["roleIdentities"][role],"Launcher process identities disagree");
            proc.clone()
        };
        let control=match record.get("frameControlRequested"){
            Some(v)=>v.as_bool().context("Invalid launcher frameControlRequested boolean")?,
            None=>false,
        };
        if control {
            ensure!(role=="A" && receipt["mode"]=="EarlyMovement" && receipt["scope"]=="windows-live-early-movement",
                "Frame control requires the original Windows A EarlyMovement receipt");
        }
        let session=n(&receipt,"sessionId")?;
        let process=n(&record,"identity")?;
        let pid=n(&record,"pid")?;
        ensure!(receipt["runId"]==run && session>0 && process>0 && pid>0,"Invalid launcher identity");
        let stem=match role {
            "Blank"=>"blank-client", "A"=>"client-a", "B"=>"client-b",
            "BClean"=>"client-b-2", "BCrash"=>"client-b-3", _=>bail!("Unknown client role"),
        };
        ensure!(record["trace"]==format!("{stem}.trace.jsonl") && record["log"]==format!("{stem}.log")
            && (!control || record["stderr"]==format!("{stem}.stderr.log")), "Wrong client log or capture path");
        let relative=text(&record,"frameDirectory")?.replace('\\',"/");
        ensure!(relative.split('/').all(|part|!matches!(part,""|"."|"..") && !part.contains(':')),
            "Expected the original role's relative frame directory");
        let trace=logs.join(text(&record,"trace")?);
        let first=BufReader::new(fs::File::open(&trace)?).lines().next().context("Missing PF1 header")??;
        let header=strict::parse(&first)?;
        ensure!(header["kind"]=="capture" && header["schemaVersion"]==1 && header["role"]=="client" &&
            header["runId"]==session && header["sessionId"]==session && header["process"]==process,
            "Client capture header and process receipt disagree");
        ensure!(testing.symlink_metadata()?.file_type().is_dir(), "Redirected testing run directory");
        let mut directory = testing;
        for part in relative.split('/') {
            directory.push(part);
            ensure!(directory.symlink_metadata()?.file_type().is_dir(), "Redirected frame directory");
        }
        ensure!(directory.ends_with(format!(".data/frames-{stem}")), "Foreign frame directory");
        let mut log=log_rows(BufReader::new(fs::File::open(logs.join(text(&record,"log")?))?),control,false)?;
        if let Some(stderr)=record["stderr"].as_str().filter(|f|control && !f.is_empty()){
            let path=logs.join(stderr);
            if path.is_file(){log.extend(log_rows(BufReader::new(fs::File::open(path)?),control,true)?);}
        }
        let report=json!({"schemaVersion":1,"scope":"rendered-window-readback","role":role,"status":"unavailable",
            "runId":run,"sessionId":session,"process":process,"pid":pid,"frames":[]});
        Ok(Self{control,log,trace,header,directory,report,samples:None,images:BTreeMap::new()})
    }

    fn readback(&self,kind:&str,entry:&mut V)->Result<()>{
        let r=one(&self.log,"client_frame_readback",|v|v["kind"]==kind)?;
        let x=one(&self.log,"client_render_extraction",|v|v["bevy_frame"]==r["bevy_frame"])?;
        let filename=format!("{kind}.png");
        let path=self.directory.join(&filename);
        *entry=scene::scene(x,r,kind,&path)?;
        if kind.starts_with("control-"){
            ensure!(!self.log.iter().any(|v|v["producer"]=="client_frame_readback" && v["kind"]!=kind &&
                v["bevy_frame"]==r["bevy_frame"]),"Control frame ID assigned to another readback");
            entry["drawnMetres"]=json!(scene::body(x)?);
        }else{scene::ordinary(&self.log,x,r,entry)?;}
        let width=u32::try_from(digits(text(r,"width")?)?)?;
        let height=u32::try_from(digits(text(r,"height")?)?)?;
        if let Some(samples)=&self.samples {
            if kind=="blank" {
                ensure!(x["pf1_frame"]=="None" && x["pf1_status"]=="unavailable",
                    "Blank extraction claims a confirmed Movement sample");
            }else if matches!(kind,"movement"|"contact"){
                let pf1=option(text(x,"pf1_frame")?)?.context("No original PF1 frame")?;
                let frame=samples.get(&pf1).context("Missing original PF1 image sample")?;
                collection::image_sample(frame,x,[width,height])?;
                entry["pf1Frame"]=json!(pf1);
                entry["pf1Sequence"]=frame["sequence"].clone();
            }
        }
        ensure!(path.symlink_metadata()?.file_type().is_file(),"Expected an ordinary process PNG");
        entry["pixels"]=pixels::inspect(&path,width,height,kind)?;
        if let Some(pin)=self.report.get(format!("{kind}Sha256")) {
            ensure!(entry["pixels"]["sha256"]==*pin,"Collected {kind} image changed");
        }
        entry["png"]=json!(filename);
        ensure!(entry["pixels"]["complete"]==true,"Pixel samples are incomplete for this checkpoint");
        entry["status"]=json!("needs-human-inspection");
        eprintln!("needs-human-inspection {} sha256={}",path.display(),text(&entry["pixels"],"sha256")?);
        Ok(())
    }

    fn contact(&mut self)->Result<V>{
        let earlier=self.image("movement");
        let contact=self.image("contact");
        let prior=earlier.and_then(|movement|{
            if let Ok(image)=&contact {
                contact_identity(&movement,image)?;
            }
            Ok(())
        });
        if let Err(reason)=prior {
            let why=format!("Preceding movement evidence unavailable: {reason:#}");
            if contact.is_ok(){
                let report=self.images.get_mut("contact").context("missing contact receipt")?;
                report["status"]=json!("unavailable");
                report["reason"]=json!(why);
            }
            bail!("{why}");
        }
        contact
    }
    fn images_for(&self,kind:&str)->V{
        let mut order=match kind{
            "blank-window"=>vec!["blank"],
            "movement-window"|"held-frame-pair"=>vec!["movement"],
            _=>vec!["movement","contact"],
        };
        if kind=="held-frame-pair" || kind=="role" {
            order.push("control-stall");
            order.extend(self.images.keys().map(String::as_str).filter(|k|k.starts_with("control-") && *k!="control-stall"));
        }
        json!(order.into_iter().filter_map(|k|self.images.get(k)).collect::<Vec<_>>())
    }
    fn image(&mut self,kind:&str)->Result<V>{
        if let Some(previous)=self.images.get(kind) {
            if previous["status"]=="needs-human-inspection" {
                // Reuse decoded pixels only while the original image bytes remain bound.
                if !image_matches(&self.directory.join(format!("{kind}.png")),&previous["pixels"]["sha256"]){
                    let mut changed=previous.clone();
                    changed["status"]=json!("unavailable");
                    changed["reason"]=json!("Original frame changed or disappeared during review");
                    self.images.insert(kind.to_owned(),changed);
                }
            }
        }else{
            let mut entry=json!({"kind":kind});
            if let Err(e)=self.readback(kind,&mut entry) {
                entry["status"]=json!("unavailable");entry["reason"]=json!(format!("{e:#}"));
                if kind == "contact"
                    && let Ok(loss) = one(&self.log, "client_frame_readback_view_loss", |_| true)
                {
                    entry["viewportLoss"] = loss.clone();
                }
                if kind == "contact" {
                    let transitions = viewport_transitions(&self.log);
                    if !transitions.is_empty() {
                        entry["viewportTransitions"] = json!(transitions);
                    }
                }
            }
            self.images.insert(kind.to_owned(),entry);
        }
        let entry=&self.images[kind];
        if let Some(reason)=entry["reason"].as_str(){bail!("{reason}");}
        Ok(entry.clone())
    }
}

pub fn run(id:&str,case:&V,inputs:&V,work:&Path)->Result<V>{
    ensure!(case["selector"]==id && case["source"]=="tools/pipeline/domains/rendering/native/src/frames.rs","Unknown frame selector");
    let (key,role)=match id{
        "blank-window"=>("BlankValidationDirectory","Blank"),
        "held-frame-pair"=>("ControlValidationDirectory","A"),
        "movement-window"|"contact-after-movement"=>("ValidationDirectory",inputs["Role"].as_str().unwrap_or("A")),
        _=>bail!("Unknown frame case"),
    };
    let dir=inputs.get(key).unwrap_or(&inputs["ValidationDirectory"]).as_str().with_context(||format!("Supply {key}"))?;
    let directory=fs::canonicalize(dir)?;
    LOADED.with(|cache| {
        let mut loaded=cache.borrow_mut();
        let key=(directory,role.to_owned());
        if !loaded.contains_key(&key){let snapshot=Snapshot::load(&key.0,role)?;loaded.insert(key.clone(),snapshot);}
        let snapshot=loaded.get_mut(&key).unwrap();
        let mut report=snapshot.report.clone();
        let result=match id{
            "blank-window"=>snapshot.image("blank"),
            "movement-window"=>snapshot.image("movement"),
            "contact-after-movement"=>snapshot.contact(),
            _=>control::review(snapshot,work),
        };
        report["frames"]=snapshot.images_for(id);
        match &result {
            Ok(evidence)=>{
                ensure!(evidence["status"]=="needs-human-inspection","Unresolved image evidence");
                report["status"]=json!("needs-human-inspection");
                if id=="held-frame-pair"{report["frameControl"]=evidence.clone();}
            }
            Err(error)=>{
                report["reason"]=json!(format!("{error:#}"));
                let partial=work.join("control-partial.json");
                if id=="held-frame-pair" && partial.is_file(){report["frameControl"]=strict::file(&partial)?;}
            }
        }
        fs::write(work.join("frames.json"),serde_json::to_vec_pretty(&report)?)?;
        result?;
        Ok(report)
    })
}
// Compatibility output keeps unavailable images and partial control evidence.
// The registered selectors above still require every selected checkpoint.
pub fn role_report(path:&Path,role:&str,work:&Path)->Result<V>{
    ensure!(matches!(role,"Blank"|"A"|"B"|"BClean"|"BCrash"),"Unknown launcher role");
    let mut snapshot=match fs::canonicalize(path).context("Invalid review folder").and_then(|p|Snapshot::load(&p,role)){
        Ok(v)=>v,
        Err(e)=>return Ok(json!({"schemaVersion":1,"scope":"rendered-window-readback","role":role,
            "status":"unavailable","runId":null,"sessionId":null,"process":null,"pid":null,
            "frames":[],"reason":format!("{e:#}")})),
    };
    let mut report=snapshot.report.clone();
    let image_result = if role == "Blank" {
        snapshot.image("blank")
    } else {
        snapshot.contact()
    };
    record_role_images(&mut report, image_result);
    if snapshot.control{
        match control::review(&mut snapshot,work){
            Ok(evidence)=>report["frameControl"]=evidence,
            Err(e)=>{
                report["frameControl"]=strict::file(&work.join("control-partial.json"))?;
                let reason = json!(format!("{e:#}"));
                if report.get("reason").is_none() {
                    report["reason"] = reason.clone();
                }
                report["frameControlReason"] = reason;
                report["status"] = json!("unavailable");
            }
        }
    }
    report["frames"]=snapshot.images_for(if role=="Blank"{"blank-window"}else{"role"});
    Ok(report)
}

fn record_role_images(report: &mut V, result: Result<V>) {
    match result {
        Ok(_) => report["status"] = json!("needs-human-inspection"),
        Err(error) => {
            report["status"] = json!("unavailable");
            report["reason"] = json!(format!("{error:#}"));
        }
    }
}

pub fn synthetic(id:&str,case:&V,_:&V,work:&Path)->Result<V>{fixtures::run(id,case,work)}
