//! These fixtures exercise parsing and evidence binding. The opaque file in
//! the digest controls is never accepted as a decoded image.
use super::*;

const VIEW:&str="client_render_extraction bevy_frame=125 screen=Movement epoch=Some(7) confirmed_tick=Some(94) owner=None cue_id=Some(4) viewport=Some([800, 600]) camera_m=Some([0.0, 7.0, 10.0]) camera_xyzw=Some([0.0, 0.0, 0.0, 1.0]) visible_body_m=Some([0.01, 0.0, 0.0]) visible_sensor_cue=true ui_mode=true ui_controls=true ui_tick=true ui_owner=true ui_cue=true visible_floor=true pf1_frame=Some(108) pf1_status=queued";
const IMAGE:&str=r#"client_frame_readback kind=contact screen=Movement bevy_frame=125 confirmed_tick=Some(94) cue_id=Some(4) width=800 height=600 path="contact.png""#;
const REQUEST:&str="client_frame_readback_request kind=contact attempt=1 screen=Movement bevy_frame=125";

fn joined(work:&Path,duplicate:bool)->Result<V>{
    let path=work.join("contact.png");
    fs::write(&path,[1u8,2,3])?;
    let mut lines=vec![VIEW.replace("=125","=124"),REQUEST.to_string(),VIEW.to_string()];
    if duplicate {lines.push(VIEW.to_string());}
    lines.push(IMAGE.replace("\"contact.png\"",&serde_json::to_string(&path)?));
    let file=work.join("client.log");
    fs::write(&file,lines.join("\n"))?;
    let log=log_rows(BufReader::new(fs::File::open(file)?),false,false)?;
    let r=one(&log,"client_frame_readback",|v|v["kind"]=="contact")?;
    let x=one(&log,"client_render_extraction",|v|v["bevy_frame"]==r["bevy_frame"])
        .context("Missing or repeated extraction for contact.png")?;
    let q=one(&log,"client_frame_readback_request",|v|v["bevy_frame"]==r["bevy_frame"])?;
    scene::request(q,x,r)?;
    let evidence=scene::scene(x,r,"contact",&path)?;
    let witness=json!({"name":"movement.png","process":9,"frame":"125","epoch":"Some(7)","tick":"Some(94)",
        "status":"original-readback-retained; independent-pixel-and-PF1-review-pending",
        "requestLine":2,"extractionLine":3,"readbackLine":4,"requestRaw":lines[1].replace("kind=contact","kind=movement"),
        "extractionRaw":lines[2],"originalRaw":lines[3].replace("kind=contact","kind=movement").replace("contact.png","movement.png")});
    let original=lines.join("\n").replace("kind=contact","kind=movement").replace("contact.png","movement.png");
    collection::witness(&witness,&original,9,false)?;
    ensure!(collection::witness(&witness,&original,10,false).is_err()
        && collection::witness(&witness,&original.replace("attempt=1","attempt=2"),9,false).is_err()
        && collection::witness(&witness,&original,9,true).is_err(),
        "Changed launcher witness accepted");
    let exit="client_leave phase=requested scope=local epoch=7 tick=96\nclient_leave phase=disconnected scope=local epoch=7";
    let mut record=json!({"visual":witness,"baselineEpoch":"7","stop":{
        "verdict":"client-local-disconnect","epoch":7,"requestedTick":96}});
    collection::stop_identity(&record,exit,false)?;
    record["baselineEpoch"]=json!("8");
    ensure!(collection::stop_identity(&record,exit,false).is_err(),"Foreign baseline accepted");
    record["baselineEpoch"]=json!("7");
    record["visual"]["epoch"]=json!("Some(8)");
    ensure!(collection::stop_identity(&record,exit,false).is_err(),"Foreign extracted epoch accepted");
    let blank=json!({"visual":{"epoch":"None","tick":"None"},"stop":{"verdict":"blank-local-exit"}});
    collection::stop_identity(&blank,"client_leave phase=local_exit scope=no_session epoch=none",true)?;
    ensure!(collection::stop_identity(&blank,exit,true).is_err(),"Blank accepted a session exit");
    let digest=strict::digest(&fs::read(&path)?);
    let other=work.join("changed-frame.png");
    fs::write(&other,[1u8,2,4])?;
    ensure!(image_matches(&path,&json!(digest)) && !image_matches(&other,&json!(digest)),
        "The previous frame digest must not cover different image bytes");
    let extractions=log.iter().filter(|v|v["producer"]=="client_render_extraction").count();
    let movement=log.iter().filter(|v|v["producer"]=="client_render_extraction" && v["screen"]=="Movement").count();
    ensure!(extractions==2 && movement==2 && r["bevy_frame"]=="125" &&
        evidence["bevyFrame"]==125 && x["line"]==3 && r["line"]==4 &&
        digest=="039058C6F2C0CB492C533B0A4D14EF77CC0F78ABCCCED5287D84A1A2011CFB81",
        "Joined request, extraction, readback or digest differs");
    Ok(json!({"extraction":extractions,"movementExtraction":movement,"frames":[{"name":"contact.png","frame":r["bevy_frame"],
        "logLine":r["line"],"extractionLine":x["line"],"sha256":digest}]}))
}

fn exercise(id:&str,work:&Path)->Result<V>{
    let mut x=scene::parse(VIEW,10,false)?;
    let mut r=scene::parse(IMAGE,30,false)?;
    let mut q=scene::parse(REQUEST,9,false)?;
    let stall=json!({"bevyFrame":125,"pf1Frame":108,"stdoutLines":{"readback":30}});
    let end=json!({"line":12});
    let done=json!({"bevy_frame":"125","pf1_frame":"108","line":13});
    let mut first=json!({"bevyFrame":127,"pf1Frame":110,"stdoutLines":{"request":14}});
    match id{
        "camera-and-late-writer"=>{
            queued(&x,108)?;
            let pf1=json!({"kind":"frame","frame":108,"sequence":112,"epoch":7,"confirmedTick":94,
                "renderExtent":{"value":[800,600]},"outputExtent":{"value":[800,600]}});
            collection::image_sample(&pf1,&x,[800,600])?;
            for (key,value) in [("frame",json!(107)),("epoch",json!(8)),("confirmedTick",json!(95)),
                ("renderExtent",json!({"unavailable":"unsupported"})),("outputExtent",json!({"value":[801,600]}))] {
                let mut wrong=pf1.clone();
                wrong[key]=value;
                ensure!(collection::image_sample(&wrong,&x,[800,600]).is_err(),"Foreign PF1 {key} accepted");
            }
            ensure!(control::exhausted(4,359,false) && control::exhausted(4,360,true) &&
                !control::exhausted(4,359,true) && !control::exhausted(3,359,false),
                "Inconsistent candidate cutoff or pair limit");
            ensure!(release(&stall,&end,&[&done],Some(&first))?==13,"Wrong hold marker line");
            let view=scene::scene(&x,&r,"contact",Path::new("contact.png"))?;
            ensure!(view["cameraMetres"][1]==7.0 && view["cameraOrientation"][3]==1.0,"Wrong camera");
            return Ok(view);
        }
        "floor-visibility"=>x["visible_floor"]=json!("false"),
        "body-vector-length"=>x["visible_body_m"]=json!("Some([1, 2])"),
        "viewport-mismatch"=>x["viewport"]=json!("Some([801, 600])"),
        "readback-before-extraction"=>x["line"]=json!(31),
        "crossed-cue"=>{
            let before=json!({"pf1Frame":107,"state":{"epoch":7,"tick":93,"bodyId":"2"},
                "pixels":{"sha256":strict::digest(b"movement")}});
            let after=json!({"pf1Frame":108,"state":{"epoch":7,"tick":94,"bodyId":"2"},
                "pixels":{"sha256":strict::digest(b"contact")}});
            contact_identity(&before,&after)?;
            let mut wrong_frame=after.clone();
            wrong_frame["pf1Frame"]=before["pf1Frame"].clone();
            ensure!(contact_identity(&before,&wrong_frame).is_err(),"Reused PF1 image sample accepted");
            let mut copied=after.clone();
            copied["pixels"]=before["pixels"].clone();
            ensure!(contact_identity(&before,&copied).is_err(),"Copied Movement PNG accepted as Contact");
            for (key,value) in [("epoch",json!(8)),("bodyId",json!("3")),("tick",json!(92))] {
                let mut wrong=after.clone();
                wrong["state"][key]=value;
                ensure!(contact_identity(&before,&wrong).is_err(),"Crossed Movement {key} accepted");
            }
            x["cue_id"]=json!("Some(5)");
        }
        "wrong-pf1-frame"=>queued(&x,109)?,
        "dropped-pf1-frame"=>{x["pf1_status"]=json!("dropped");queued(&x,108)?;}
        "missing-render-completion"=>{release(&stall,&end,&[],Some(&first))?;}
        "duplicate-render-completion"=>{release(&stall,&end,&[&done,&done],Some(&first))?;}
        "request-before-release"|"first-successor-ineligible"=>{
            if id=="request-before-release" {first["stdoutLines"]["request"]=json!(12);}
            else {first["bevyFrame"]=json!(126);}
            release(&stall,&end,&[&done],Some(&first))?;
        }
        "blank-without-state"=>{
            r["kind"]=json!("blank");r["screen"]=json!("Blank");r["path"]=json!("\"blank.png\"");
            x["screen"]=json!("Blank");x["visible_sensor_cue"]=json!("false");
            for k in ["confirmed_tick","cue_id"]{r[k]=json!("None");}
            for k in ["confirmed_tick","cue_id","epoch","owner","visible_body_m"]{x[k]=json!("None");}
            return scene::scene(&x,&r,"blank",Path::new("blank.png"));
        }
        "contact-world-cue"=>x["visible_sensor_cue"]=json!("false"),
        "contact-hud-cue"=>x["ui_cue"]=json!("false"),
        "wrong-process-png"=>r["path"]=json!("\"other/contact.png\""),
        "camera-zero-quaternion"=>x["camera_xyzw"]=json!("Some([0, 0, 0, 0])"),
        "nonnumeric-body"=>x["visible_body_m"]=json!("Some([0.0, \"bad\", 0.0])"),
        "request-before-extraction"|"repeated-extraction"=>return joined(work,id=="repeated-extraction"),
        "request-after-extraction"|"wrong-request-kind"=>{
            if id=="wrong-request-kind"{q["kind"]=json!("movement");}else{q["line"]=json!(11);}
            scene::request(&q,&x,&r)?;
        }
        _=>bail!("Unknown frame control {id}"),
    }
    scene::scene(&x,&r,"contact",Path::new("contact.png"))
}

pub(super) fn run(id:&str,case:&V,work:&Path)->Result<V>{
    ensure!(case["selector"]==id && case["source"]=="tools/pipeline/domains/rendering/native/src/frames/fixtures.rs","Wrong frame evidence mapping");
    let positive=matches!(id,"blank-without-state"|"camera-and-late-writer"|"request-before-extraction");
    ensure!(case.get("refusal").is_some_and(|v|if positive{v.is_null()}else{v.is_string()}),"Frame control changed its expected outcome");
    let result=exercise(id,work);
    let label=text(case,"label")?;
    if let Some(reason)=case["refusal"].as_str(){
        let refusal=format!("{:#}",result.err().context("Expected a frame refusal")?);
        ensure!(!reason.is_empty() && refusal.contains(reason),"Expected {reason}, observed {refusal}");
        return Ok(json!({"label":label,"refused":refusal}));
    }
    Ok(json!({"label":label,"report":result?}))
}
