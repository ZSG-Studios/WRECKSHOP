use super::*;
use crate::timing::capture::read;
use std::collections::HashSet;
use std::fs;

pub(super) fn stream(data:&str,c:&V,authority:bool)->Result<Vec<V>> {
    let identity=json!({"runId":c["Run"],"sessionId":c["Session"]});
    let key=if authority{"AuthorityProcess"}else{"ClientProcess"};
    let cap=read(data,&identity,&json!({"process":n(c,key)?}),authority)?;
    ensure!(cap.finished && cap.dropped==0, "Original H11 control or complete client capture unavailable");
    let mut lines=data.lines();
    let mut out=vec![strict::parse(lines.next().context("missing PF1 header")?)?];
    out.extend(cap.rows);
    out.push(strict::parse(lines.next_back().context("missing PF1 footer")?)?);
    Ok(out)
}

fn qpc(row: &V, key: &str) -> Result<i64> {
    row[key].as_i64().filter(|&value| value > 0)
        .with_context(|| format!("Expected a positive signed QPC count for {key}."))
}

// Update can apply several confirmations before Last publishes a frame.
// Only the last applied link before the selected sample owns this carry.
fn carry(frames:&[V], prior:&V, selected:&V, confirm:i64, sample:i64)->Result<()> {
    let from=n(prior,"sequence")?;
    let through=n(selected,"sequence")?;
    let mut closed=frames.iter().filter(|row|row["kind"]=="frame" &&
        row["sequence"].as_u64().is_some_and(|seq|from<seq && seq<=through)).peekable();
    ensure!(closed.peek().is_some_and(|row|row["frame"]==prior["frame"]),
        "Missing closed confirmation frame");
    let mut previous=confirm;
    for frame in closed {
        ensure!(frame["epoch"]==prior["epoch"] && frame["confirmedTick"]==prior["tick"],
            "Carried confirmation identity differs");
        let at=qpc(frame,"h11Qpc")?;
        ensure!(previous<=at && at<=sample,"Carried confirmation QPC order differs");
        previous=at;
    }
    Ok(())
}

fn occurrence(rows:&[V], window:&Window, client_text:&str, log:&str, w:&V, bound:&V)->Result<V>{
    ensure!(bound.is_object() && w.is_object(),"Missing independently established H11 clock domain or source bindings");
    let c=window.control;
    let x=&c["ClientExtraction"];
    for k in ["Run","Session","AuthorityProcess","ClientProcess","StallUpdate","ClientFrame","ConfirmedTick"]{
        ensure!(n(c,k)?==n(w,k)?,"Foreign event");
    }
    for k in ["DomainRef","UpdateRef","ClientRef","ExtractionRef","ObservationRef"]{
        ensure!(text(bound,k)?==text(w,k)?,"Foreign source");
    }
    ensure!(c["ObservationRef"]==w["ObservationRef"] && x["SourceRef"]==w["ExtractionRef"],"Foreign source");
    let mut markers=rows.iter().filter(|r|r.get("h11BeginQpc").is_some() || r.get("h11ResumeQpc").is_some());
    let u=markers.next().context("missing QPC bracket")?;
    ensure!(markers.next().is_none() && u["update"]==c["StallUpdate"],"Expected one QPC bracket on the designated original H11 update");
    let f=window.client.iter().find(|v|v["kind"]=="frame" && v["frame"]==c["ClientFrame"]).context("missing PF1")?;
    ensure!(n(f,"sequence")?==n(w,"FrameSequence")?,"Wrong frame sequence");
    let epoch=n(f,"epoch")?;
    ensure!(epoch>0,"Original H11 client epoch unavailable");
    let mut first_confirmation=None;
    let mut prior=None;
    let mut prior_qpc=None;
    let mut published=0;
    for line in client_text.lines(){
        let item=strict::parse(line)?;
        if item["sequence"]==f["sequence"] {break;}
        if item["kind"]=="frame" {
            published=n(&item,"frame")?;
            ensure!(item["epoch"].as_u64()==Some(epoch) || (prior.is_none() && item["epoch"].is_null()),
                "Original H11 client epoch was interrupted");
        }
        if item["kind"]=="link" && item["phase"]=="clientConfirmed" {
            // Update applies confirmations before Last publishes that frame.
            // A valid prior confirmation may remain visible on later frames.
            ensure!(n(&item,"frame")?>published,"Confirmation follows its closed PF1 frame");
            ensure!(n(&item,"epoch")?==epoch,"Unmatched confirmation");
            let at=qpc(&item,"h11Qpc")?;
            ensure!(prior_qpc.is_none_or(|previous|previous<=at),"Original H11 confirmation QPC went backwards");
            prior_qpc=Some(at);
            if first_confirmation.is_none() { first_confirmation=Some(item.clone()); }
            prior=Some(item);
        }
    }
    let prior=prior.context("Unmatched confirmation")?;
    ensure!(n(&prior,"sequence")?==n(w,"ConfirmationSequence")? &&
        prior["tick"].as_u64().context("Expected unsigned integer for confirmationTick")?==n(f,"confirmedTick")?
        && n(&prior,"epoch")?==n(f,"epoch")?,"Unmatched confirmation");
    ensure!((1..=n(f,"frame")?).contains(&n(&prior,"frame")?),"Unmatched confirmation frame");
    ensure!(n(f,"confirmedTick")?<=n(u,"committedBefore")?,"Confirmation exceeds pre-hold Host commit");
    let index=usize::try_from(n(w,"ExtractionLine")?)?.checked_sub(1).context("Missing extraction line")?;
    let line=log.lines().nth(index).context("Missing extraction line")?;
    // Variable presentation fields between the prefix and suffix must not
    // shadow the selected extraction identity, queue status or QPC stamp.
    for key in ["bevy_frame=","screen=","epoch=","confirmed_tick=","pf1_frame=","pf1_status=","h11_extract_qpc="] {
        ensure!(line.split_ascii_whitespace().filter(|part|part.starts_with(key)).count()==1,
            "Unmatched native extraction: expected one {key} field");
    }
    let m=regex::Regex::new(r"^client_render_extraction bevy_frame=([0-9]+) screen=Movement epoch=Some\(([0-9]+)\) confirmed_tick=Some\(([0-9]+)\) .* pf1_frame=Some\(([0-9]+)\) pf1_status=queued h11_extract_qpc=([0-9]+)$")?
        .captures(line).context("Unmatched native extraction")?;
    for (i,key) in [n(x,"BevyFrame")?,n(f,"epoch")?,n(f,"confirmedTick")?,n(f,"frame")?].into_iter().enumerate(){
        ensure!(m[i+1].parse::<u64>()?==key,"Unmatched native extraction");
    }
    let extract=m[5].parse::<i64>().context("Expected a signed extraction QPC count.")?;
    let begin=qpc(u,"h11BeginQpc")?;
    let resume=qpc(u,"h11ResumeQpc")?;
    let confirm=qpc(&prior,"h11Qpc")?;
    let sample=qpc(f,"h11Qpc")?;
    ensure!(confirm<=sample && begin<sample && sample<resume && sample<=extract,
        "PF1 outside observed hold or reversed client observations");
    carry(window.client,&prior,f,confirm,sample)?;
    let baseline=regex::Regex::new(r"^client_observation local_us=[0-9]+ epoch=([0-9]+) tick=([0-9]+) body_id=[0-9]+ .* baseline=true$")?;
    let mut baselines=log.lines().enumerate().filter_map(|(line,row)|baseline.captures(row).map(|m|(line,m)));
    let original_baseline=if let (Some((line, row)), None, Some(link)) =
        (baselines.next(),baselines.next(),first_confirmation) {
        let tick=n(&link,"tick")?;
        let qpc=qpc(&link,"h11Qpc")?;
        if line < index && row[1].parse::<u64>()?==epoch && row[2].parse::<u64>()?==tick && qpc < begin {
            json!({"Line":line+1,"Epoch":epoch,"Tick":tick,"ConfirmationSequence":link["sequence"],"Qpc":qpc})
        } else { V::Null }
    } else { V::Null };
    Ok(json!({"ConfirmationInside":confirm>begin && confirm<resume,"ExtractionInside":extract<resume,
        "OriginalPreHoldBaseline":original_baseline,"FirstStockOffer":first_stock_offer(log,epoch)?}))
}

// A prints each input as it is offered, with the Host tick it had confirmed.
// Only the first line counts. An unexpected first line is contradictory evidence,
// never a reason to look for a later match.
fn first_stock_offer(log:&str, epoch:u64)->Result<V>{
    let Some((line,row))=log.lines().enumerate().find(|(_,row)|row.starts_with("client_input ")) else {
        return Ok(V::Null);
    };
    let m=regex::Regex::new(r"^client_input local_us=[0-9]+ epoch=([0-9]+) sequence=1 confirmed_tick=([0-9]+) target_tick=([0-9]+) action=take$")?
        .captures(row).context("Original H11 A first input is not the stock Take")?;
    let confirmed=m[2].parse::<u64>()?;
    let target=m[3].parse::<u64>()?;
    ensure!(m[1].parse::<u64>()?==epoch && confirmed<target,"Original H11 A first stock offer identity differs");
    Ok(json!({"Line":line+1,"Epoch":epoch,"ConfirmedTick":confirmed,"TargetTick":target}))
}

pub(super) fn closed(bytes:&[u8], pin:&str, window:&Window, correlation:Option<(&str,&str,&V,&V)>)->Result<V>{
    ensure!(!bytes.is_empty() && strict::digest(bytes)==pin,"authorityUpdateCapture source digest mismatch");
    let mut rows=std::str::from_utf8(bytes)?.lines().map(strict::parse).collect::<Result<Vec<_>>>()?;
    ensure!(rows.len()>=5,"Original H11 recovery window unavailable");
    let footer=rows.pop().unwrap();
    let header=&rows[0];
    let updates=&rows[1..];
    ensure!(footer["kind"]=="end" && footer["written"]==updates.len() && footer["attempted"]==updates.len() &&
        footer["droppedRecords"]==0,"Invalid authorityUpdateCapture lossless footer");
    for (i,r) in updates.iter().enumerate() {
        ensure!(r["kind"]=="authorityUpdate" && r["update"]==i+1, "Invalid update ordinal");
    }
    let at=usize::try_from(n(window.control,"StallUpdate")?)?;
    ensure!(at>=2 && at<updates.len(),"Original H11 recovery window unavailable");
    let mut end=at;
    while end<updates.len() && n(&updates[end],"due")?!=n(&updates[end],"committedAfter")? {end+=1;}
    ensure!(end<updates.len(),"Original H11 recovery window unavailable");
    let observed=Window{header, ..*window};
    let mut report=observed.verify(&updates[at-2..=end], updates)?;
    if let Some((lines,log,witness,bound))=correlation {
        report["Occurrence"]=occurrence(updates,&observed,lines,log,witness,bound)?;
    }
    Ok(report)
}

// Only the independent reviewer supplies references, clock domain and expected
// byte digests. Never mint them from the sources being graded.
pub(super) fn public(binding:&V)->Result<V>{
    let c=&binding["Control"];
    let w=&binding["Witness"];
    let b=&binding["BoundSources"];
    let mut refs=HashSet::new();
    let mut data=BTreeMap::new();
    let mut receipts=json!({});
    for name in ["Update","Authority","Client","Extraction"]{
        let s=&binding["Sources"][name];
        let key=format!("{name}Ref");
        let source=text(s,"SourceRef")?;
        let pin=text(&w["SourceDigests"],name)?;
        ensure!(refs.insert(source) && b[&key]==source && w[&key]==source,"Missing or inconsistent H11 {name} source binding");
        let bytes=fs::read(text(s,"Path")?)?;
        ensure!(!bytes.is_empty() && strict::digest(&bytes)==pin,"H11 {name} source digest mismatch");
        data.insert(name,String::from_utf8(bytes)?);
        receipts[name]=json!({"SourceRef":source,"Sha256":pin});
    }
    let host=stream(&data["Authority"],c,true)?;
    let client=stream(&data["Client"],c,false)?;
    let window=Window{control:c,contexts:&binding["SolveContexts"],header:&V::Null,authority:&host,client:&client};
    let mut result=closed(data["Update"].as_bytes(),text(&w["SourceDigests"],"Update")?,&window,
        Some((&data["Client"],&data["Extraction"],w,b)))?;
    result["SourceReceipts"]=receipts;
    Ok(result)
}
