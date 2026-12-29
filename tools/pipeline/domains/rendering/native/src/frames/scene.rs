use super::*;
use std::sync::LazyLock;
use regex::Regex;

static KEY: LazyLock<Regex> = LazyLock::new(||Regex::new(r" ([a-z][a-z0-9_]*)=").unwrap());

pub(super) fn parse(line:&str, index:usize, stderr:bool)->Result<V>{
    let producer=line.split_once(' ').context("Incomplete frame evidence line")?.0;
    let mut row=json!({"line":index,"producer":producer,"stderr":stderr});
    let mut fields=KEY.captures_iter(line).peekable();
    while let Some(field)=fields.next(){
        let from=field.get(0).unwrap().end();
        let to=fields.peek().map_or(line.len(),|f|f.get(0).unwrap().start());
        let key=&field[1];
        ensure!(row.get(key).is_none(),"Duplicate frame field {key}");
        row[key]=V::String(line[from..to].to_string());
    }
    Ok(row)
}

pub(super) fn one<'a>(log:&'a [V], producer:&str, accept:impl Fn(&V)->bool)->Result<&'a V>{
    let mut rows=log.iter().filter(|row|row["producer"]==producer && accept(row));
    let result=rows.next().with_context(||format!("Missing {producer}"))?;
    ensure!(rows.next().is_none(),"Repeated {producer}");
    Ok(result)
}
pub(super) fn digits(raw:&str)->Result<u64>{
    ensure!(!raw.is_empty() && raw.bytes().all(|v|v.is_ascii_digit()),"Expected decimal identity");
    Ok(raw.parse()?)
}
fn some(raw:&str)->Result<&str>{
    raw.strip_prefix("Some(").and_then(|s|s.strip_suffix(')')).context("Missing option value")
}
pub(super) fn option(raw:&str)->Result<Option<u64>>{
    if raw=="None" {Ok(None)} else {Ok(Some(digits(some(raw)?)?))}
}
pub(super) fn vector(raw:&str,len:usize)->Result<Vec<f64>>{
    let parts=serde_json::from_str::<Vec<V>>(raw)?;
    ensure!(parts.len()==len,"Unexpected camera vector length");
    parts.iter().map(|v|v.as_f64().filter(|n|n.is_finite()).context("Invalid camera vector component")).collect()
}
pub(super) fn body(scene:&V)->Result<Vec<f64>>{vector(some(text(scene,"visible_body_m")?)?,3)}

// Compare a captured path using its recorded drive syntax, independent of the review host.
pub(super) fn path_matches(actual: &str, expected: &Path) -> Result<bool> {
    let expected = expected.to_str().context("Invalid process PNG path")?;
    let expected = expected.strip_prefix(r"\\?\").unwrap_or(expected);
    let actual = actual.strip_prefix(r"\\?\").unwrap_or(actual);
    Ok(actual == expected || (expected.as_bytes().get(1) == Some(&b':') && actual.eq_ignore_ascii_case(expected)))
}

pub(super) fn scene(x:&V,r:&V,kind:&str,path:&Path)->Result<V>{
    let screen=if kind=="blank" {"Blank"}else{"Movement"};
    let frame=u32::try_from(digits(text(r,"bevy_frame")?)?)?;
    ensure!(r["kind"]==kind && x["bevy_frame"]==r["bevy_frame"] && n(x,"line")?<n(r,"line")? &&
        x["screen"]==screen && r["screen"]==screen && x["confirmed_tick"]==r["confirmed_tick"] &&
        x["cue_id"]==r["cue_id"] && x["ui_mode"]=="true" && x["ui_controls"]=="true" && x["visible_floor"]=="true",
        "Readback and extraction disagree or the expected layout or floor was absent");
    let actual=serde_json::from_str::<String>(text(r,"path")?)?;
    ensure!(path_matches(&actual,path)?,
        "Readback path does not match the expected process PNG");
    let (w,h)=(text(r,"width")?, text(r,"height")?);
    ensure!(!w.starts_with('0') && !h.starts_with('0') && digits(w)?>0 && digits(h)?>0 &&
        x["viewport"]==format!("Some([{w}, {h}])"), "Camera extent and readback dimensions disagree");
    let tick=option(text(r,"confirmed_tick")?)?;
    let cue=option(text(r,"cue_id")?)?;
    let epoch=option(text(x,"epoch")?)?;
    let owner=option(text(x,"owner")?)?;
    if kind=="blank" {
        ensure!(epoch.is_none() && tick.is_none() && owner.is_none() && cue.is_none() &&
            x["visible_body_m"]=="None" && x["visible_sensor_cue"]=="false","Blank extraction contains movement state");
    }else{
        ensure!(epoch.is_some() && tick.is_some() && x["ui_tick"]=="true" && x["ui_owner"]=="true",
            "Movement extraction lacks confirmed state or HUD");
        body(x)?;
    }
    if kind=="contact" {
        ensure!(cue.is_some() && x["ui_cue"]=="true" && x["visible_sensor_cue"]=="true",
            "Contact extraction lacks the HUD cue or world cue");
    }
    let orientation=vector(some(text(x,"camera_xyzw")?)?,4)?;
    ensure!(orientation.iter().any(|x|*x!=0.),"Zero camera quaternion");
    Ok(json!({"kind":kind,"bevyFrame":frame,"cameraMetres":vector(some(text(x,"camera_m")?)?,3)?,
        "cameraOrientation":orientation,"stdoutLines":{"readback":r["line"],"extraction":x["line"]}}))
}

pub(super) fn request(q:&V,x:&V,r:&V)->Result<()>{
    ensure!(q["bevy_frame"]==r["bevy_frame"] && q["screen"]==r["screen"] && q["kind"]==r["kind"] &&
        matches!(text(q,"attempt")?,"1"|"2"|"3") && n(q,"line")?<n(x,"line")?,
        "Readback lacks a matching request before extraction");
    Ok(())
}
pub(super) fn queued(x:&V,pf1:u64)->Result<()>{
    ensure!(x["pf1_frame"]==format!("Some({pf1})") && x["pf1_status"]=="queued","Movement extraction lacks the matching queued PF1 frame");
    Ok(())
}
pub(super) fn release(stall:&V,end:&V,completions:&[&V],first:Option<&V>)->Result<u64>{
    let [done]=completions else {bail!("Expected one held render completion")};
    let at=n(done,"line")?;
    let bevy=n(stall,"bevyFrame")?;
    let pf1=n(stall,"pf1Frame")?;
    ensure!(done["bevy_frame"]==bevy.to_string() && done["pf1_frame"]==pf1.to_string() &&
        at>n(end,"line")?,"Held render completion disagrees with hold");
    if let Some(a)=first {
        ensure!(n(&a["stdoutLines"],"request")?>at && n(a,"bevyFrame")?.saturating_sub(bevy)>=2 &&
            n(a,"pf1Frame")?.saturating_sub(pf1)>=2, "Candidate preceded held render completion or its successor");
    }
    Ok(at)
}

pub(super) fn ordinary(log:&[V],x:&V,r:&V,entry:&mut V)->Result<()>{
    let frame=&r["bevy_frame"];
    let kind=text(r,"kind")?;
    let q=one(log,"client_frame_readback_request",|v|&v["bevy_frame"]==frame &&
        matches!(v["kind"].as_str(),Some("blank"|"movement"|"contact")))?;
    request(q,x,r)?;
    entry["stdoutLines"]["request"]=q["line"].clone();
    if kind=="blank" {return Ok(());}
    let epoch=option(text(x,"epoch")?)?.context("No epoch")?;
    let tick=option(text(x,"confirmed_tick")?)?.context("No tick")?;
    let state=one(log,"client_observation",|v|v["epoch"]==epoch.to_string() && v["tick"]==tick.to_string())?;
    let pose=one(log,"client_frame_pose",|v|&v["bevy_frame"]==frame)?;
    let identity=text(state,"body_id")?;
    ensure!(!identity.starts_with('0') && digits(identity)?>0 && state["owner"]==x["owner"]
        && pose["body_id"]==identity && pose["epoch"]==state["epoch"] && pose["tick"]==state["tick"],
        "Client frame pose identity disagrees with the captured frame");
    ensure!(n(state,"line")?<n(pose,"line")? && n(pose,"line")?<n(q,"line")?,"Incorrect pose and request order");
    let drawn=body(x)?;
    let position=vector(text(pose,"position_m")?,3)?;
    ensure!(drawn.iter().zip(position).all(|(a,b)|(a-b).abs()<=0.001),"Extracted pose differs from the client pose by more than 1 mm");
    entry["state"]=json!({"epoch":epoch,"tick":tick,"owner":option(text(x,"owner")?)?,"bodyId":identity,
        "confirmedMillimetres":vector(text(state,"position_mm")?,3)?,"drawnMetres":drawn});
    entry["stdoutLines"]["observation"]=state["line"].clone();
    entry["stdoutLines"]["pose"]=pose["line"].clone();
    if kind=="contact"{
        let prev=one(log,"client_frame_readback",|v| v["kind"]=="movement")?;
        ensure!(digits(text(prev,"bevy_frame")?)?<n(entry,"bevyFrame")?,"Contact frame does not follow the movement frame");
    }
    if let Some(cue)=option(text(x,"cue_id")?)?{
        let event=one(log,"client_cue",|v|v["epoch"]==epoch.to_string() && v["id"]==cue.to_string())?;
        let at=digits(text(event,"tick")?)?;
        ensure!(at<=tick && n(event,"line")?<n(x,"line")?,"Delivered cue does not precede this extraction");
        entry["cue"]=json!({"id":cue,"tick":at});
        entry["stdoutLines"]["cue"]=event["line"].clone();
    }
    Ok(())
}
