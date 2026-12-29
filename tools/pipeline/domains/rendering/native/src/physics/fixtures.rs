use super::*;
mod binding;
mod mutations;

fn update(id:u64,ns:u64,due:u64,from:u64,to:u64)->V{
    json!({"kind":"authorityUpdate","update":id,"due":due,"committedBefore":from,"committedAfter":to,
        "fixedStarted":to-from,"fixedFinished":to-from,"timelineBefore":from,"timelineAfter":to,
        "driver":{"sessionPhase":"Open","sessionMode":"Shared","sharedEndpoints":2,"clockOriginNs":0,
        "sampleNs":ns,"pausedElapsedNs":0,"paused":false,"admittedVisits":to-from}})
}
fn sample(ctx:&V,tick:u64)->V{
    json!({"contextEntity":ctx["Context"],"probeEntity":ctx["Probe"],"bodyHandle":ctx["BodyHandle"],
        "lastReportedSubsteps":1,"xMetres":tick as f64*0.01})
}
fn prepared(id:u64,ns:u64,due:u64,from:u64,to:u64,contexts:&V)->V{
    let mut row=update(id,ns,due,from,to);
    let base=if id==5 {1_003_000_100_u64} else {0};
    for (k,value) in [("fixedOverstepBeforeNs",0),("fixedOverstepAfterNs",0),("receiveEndOffsetNs",base),
        ("fixedBeforeOffsetNs",base+1),("fixedAfterOffsetNs",base+1000),("sendEndOffsetNs",base+1050),
        ("updateEndOffsetNs",base+1100)] {row[k]=json!(value);}
    row["probeArmed"]=json!(true);
    for dim in ["2d","3d"]{
        row[format!("probeBefore{dim}")]=sample(&contexts[dim],from);
        row[format!("probeAfter{dim}")]=sample(&contexts[dim],to);
    }
    let mut phases=Vec::new();
    for i in 1..=to-from {
        let mut p=json!({"visit":i,"tick":from+i,"timelineTick":from+i});
        for (j,field) in visits::FIELDS.iter().enumerate() {p[*field]=json!(base+20*i+j as u64);}
        for (dim,left,right) in [("2d","simulateEndOffsetNs","writeback2dEndOffsetNs"),("3d","writeback2dEndOffsetNs","step3dEndOffsetNs")]{
            p[format!("probeBefore{dim}")]=json!({"sample":sample(&contexts[dim],from+i-1),"offsetNs":p[left]});
            p[format!("probeAfter{dim}")]=json!({"sample":sample(&contexts[dim],from+i),"offsetNs":p[right]});
        }
        phases.push(p);
    }
    row["fixedPhases"]=V::Array(phases);
    if id==5 {
        row["startNs"]=json!(7001000000u64);
        row["updateEndOffsetNs"]=json!(1004001500);
        row["h11Hold"]=json!({"anchorNs":7000000000u64,"beganNs":7002000000u64,"resumedNs":8004000000u64});
    }
    row
}
fn footer(n:usize)->V { json!({"kind":"end","attempted":n,"written":n,"droppedRecords":0}) }
fn wire(rows:&[V])->String{rows.iter().map(V::to_string).collect::<Vec<_>>().join("\n")}

struct Fixture{
    contexts:V, updates:Vec<V>, header:V, later:V, authority:Vec<V>, client:Vec<V>,
    control:V, witness:V, scope:V, log:String,
}
impl Fixture{
    fn new(case:&V)->Result<Self>{
        let contexts=json!({"2d":{"Context":23,"Probe":33,"BodyHandle":[1,2]},"3d":{"Context":24,"Probe":34,"BodyHandle":[3,4]}});
        let mut updates=vec![prepared(4,1000000000,60,59,60,&contexts),prepared(5,2000000000,120,60,68,&contexts)];
        for i in 0..7 {
            let from=68+i*8;
            updates.push(prepared(6+i,2016666667,121,from,(from+8).min(121),&contexts));
        }
        let header=json!({"kind":"authorityUpdateCapture","schemaVersion":1,"runId":90,"sessionId":92,"process":3});
        let tick=n(case,"tick")?;
        let control=json!({"Run":90,"Session":92,"AuthorityProcess":3,"ClientProcess":4,
            "ObservationRef":"synthetic-independent-stall-boundaries","StallUpdate":5,"ClientFrame":77,"ConfirmedTick":tick,
            "ClientExtraction":{"Status":"queued","SourceRef":"synthetic-extraction","Process":4,
                "Pf1Frame":77,"BevyFrame":197,"Epoch":1,"ConfirmedTick":tick}});
        let mut authority=vec![json!({"kind":"capture","schemaVersion":1,"runId":90,"sessionId":92,"process":3,"role":"authority"})];
        for k in 60..=121{
            let due=match k{60=>60,61..=68=>120,_=>121};
            authority.push(json!({"kind":"tick","sequence":k-59,"elapsedNs":k-59,
                "tick":k,"completed":k,"scheduled":due,"debt":due-k}));
        }
        authority.push(footer(62));
        let authority=capture::stream(&wire(&authority),&control,true)?;
        let mut client=vec![json!({"kind":"capture","schemaVersion":1,"runId":90,"sessionId":92,"process":4,"role":"client"})];
        let mut f=json!({"kind":"frame","sequence":1,"elapsedNs":3500000000u64,"frame":77,"epoch":1,
            "confirmedTick":tick,"appIntervalNs":{"value":n(case,"intervalNs")?}});
        let scope=json!({"DomainRef":"synthetic-qpc","UpdateRef":"synthetic-update-source","ClientRef":"synthetic-client-source",
            "ExtractionRef":"synthetic-extraction","ObservationRef":control["ObservationRef"]});
        let mut witness=scope.clone();
        for k in ["Run","Session","AuthorityProcess","ClientProcess","StallUpdate","ClientFrame","ConfirmedTick"]{
            witness[k]=control[k].clone();
        }
        witness["FrameSequence"]=json!(2);
        witness["ConfirmationSequence"]=json!(1);
        witness["ExtractionLine"]=json!(1);
        if case["fixture"]=="occurrence" {
            updates[1]["h11BeginQpc"]=json!(700);updates[1]["h11ResumeQpc"]=json!(1000);
            client.push(json!({"kind":"link","phase":"clientConfirmed","sequence":1,"elapsedNs":5,"tick":59,"epoch":1,"frame":77,"h11Qpc":710}));
            f["sequence"]=json!(2);f["elapsedNs"]=json!(6);f["h11Qpc"]=json!(800);
        }
        client.push(f);client.push(footer(client.len()-1));
        if case["fixture"]!="occurrence" {client=capture::stream(&wire(&client),&control,false)?;}
        let log="client_render_extraction bevy_frame=197 screen=Movement epoch=Some(1) confirmed_tick=Some(59) owner=None pf1_frame=Some(77) pf1_status=queued h11_extract_qpc=900".into();
        Ok(Self{contexts,updates,header,later:json!({"kind":"authorityUpdate","update":13}),authority,client,control,witness,scope,log})
    }
    fn original(&self)->String{
        let mut rows=vec![self.header.clone()];
        for k in 1..=3 { rows.push(json!({"kind":"authorityUpdate","update":k})); }
        rows.extend_from_slice(&self.updates);
        rows.push(self.later.clone());rows.push(footer(13));wire(&rows)
    }
    fn exercise(&mut self,id:&str,which:&str)->Result<V>{
        if which=="gap" || id=="original-capture-loss" {
            if id!="absent-pressure-gap"{
                self.client.pop();
                self.client.push(json!({"kind":"gap","firstSequence":2,"lastSequence":3}));
                self.client.push(json!({"kind":"end","attempted":3,"written":1,"droppedRecords":2}));
            }
            let cap=crate::timing::capture::read(&wire(&self.client),&json!({"runId":90,"sessionId":92}),&json!({"process":4}),false)?;
            if which=="gap" {
                let (lo,hi)=if id=="absent-pressure-gap"{(1,1)}else{(2,3)};
                ensure!(cap.finished && cap.gaps.iter().any(|g|g["firstSequence"].as_u64()<=Some(hi) && g["lastSequence"].as_u64()>=Some(lo)),
                    "Original bounded-pressure capture has no reconciled affected gap");
                ensure!(cap.dropped==2,"Missing invalidation");
                return Ok(json!({"Window":"Unavailable","DroppedRecords":cap.dropped}));
            }
        }
        if which=="boundary" {
            let mut row=prepared(4,1000000000,60,60,60,&self.contexts);
            let mut probes=visits::Probes::default();
            probes.verify(&row,&BTreeMap::new(),&self.contexts)?;
            row["probeAfter2d"]["xMetres"]=json!(0.61);
            probes.verify(&row,&BTreeMap::new(),&self.contexts)?;
            return Ok(row);
        }
        let original_pin=(id=="changed-original-pin").then(||strict::digest(self.original().as_bytes()));
        self.mutate(id)?;
        let client_text=wire(&self.client);
        if which=="occurrence" {self.client=capture::stream(&client_text,&self.control,false)?;}
        let window=Window{control:&self.control,contexts:&self.contexts,header:&self.header,authority:&self.authority,client:&self.client};
        match which {
            "occurrence"|"closed"=>{
                let data=self.original();
                let pin=original_pin.unwrap_or_else(||strict::digest(data.as_bytes()));
                let correlation=(which=="occurrence").then_some((client_text.as_str(),self.log.as_str(),&self.witness,&self.scope));
                capture::closed(data.as_bytes(),&pin,&window,correlation)
            }
            "window"=>window.verify(&self.updates,&self.updates),
            _=>bail!("Unknown H11 fixture {which}"),
        }
    }
}

pub(super) fn run(id:&str,case:&V,work:&Path)->Result<V>{
    ensure!(case["selector"]==id && case["source"]=="tools/pipeline/domains/rendering/native/src/physics/fixtures.rs","wrong native selector");
    // Fixture families are part of the selector contract. In particular a
    // successful gap control cannot stand in for a successful recovery.
    let which=match id {
        "writer-gap-invalidation"|"absent-pressure-gap"=>"gap",
        "solo-pause-carry"|"solo-pause-fixed-work"|"solo-carry-mismatch"|"false-solo-endpoint-debt"=>"solo",
        "zero-visit-boundary"=>"boundary",
        "closed-recovery"|"changed-original-pin"|"duplicate-hold-after-recovery"|"late-fixed-resume"=>"closed",
        "hold-residual-and-arrival"=>"window",
        _ if id.starts_with("hold-")=>"occurrence",
        _=>"window",
    };
    let positive=matches!(id,"shared-ticks-carry-and-recovery"|"solo-pause-carry"|"writer-gap-invalidation"|
        "responsive-client-during-hold"|"delayed-confirmation"|"hold-residual-and-arrival"|"closed-recovery"|
        "hold-inside"|"hold-earlier-confirmation"|"hold-later-extraction");
    let interval=if matches!(id,"shared-ticks-carry-and-recovery"|"missing-injection"|"foreign-client-frame"|
        "timeline-count"|"false-tick-debt"|"solo-pause-carry"|"solo-pause-fixed-work"|"solo-carry-mismatch"|
        "writer-gap-invalidation"|"absent-pressure-gap"|"intermediate-tick-debt"|"adjacent-timeline-offset"|
        "adjacent-overstep"|"fixed-phase-order"|"missing-3d-solve"|"unexpected-recovery-pause"|"foreign-capture-identity"|
        "false-solo-endpoint-debt"|"zero-visit-boundary"|"resume-after-receive"){1_000_000_000}else{16_666_667};
    let tick=if interval==1_000_000_000 || id=="responsive-client-during-hold" {67}else{59};
    ensure!(case["fixture"]==which && case["intervalNs"]==interval && case["tick"]==tick &&
        case.get("refusal").is_some_and(|value| if positive {value.is_null()}else{value.is_string()}),
        "H11 selector, fixture, or expected outcome differs");
    let result=if which=="solo"{mutations::pause(id)}
        else if id=="hold-inside"{binding::controls(&Fixture::new(case)?,work)}
        else{Fixture::new(case)?.exercise(id,which)};
    let label=text(case,"label")?;
    if let Some(reason)=case["refusal"].as_str(){
        let err=format!("{:#}",result.err().context("Expected refusal, observed success")?);
        ensure!(!reason.is_empty() && err.contains(reason),"Expected {reason}, observed {err}");
        return Ok(json!({"Label":label,"refused":err}));
    }
    let report=result?;
    match which {
        "solo"=>ensure!(report["Owed"]==0,"Unexpected solo charge"),
        "gap"=>ensure!(report["Window"]=="Unavailable","Expected unavailable pressure window"),
        _=>{
            ensure!(report["Owed"]==60 && report["CatchupArrivals"]==1 && report["FinalDebt"]==0 &&
                report["Hold"]==json!({"WaitNs":1002000000,"ResidualNs":4000000,"NextAdvanceNs":16666667}),"Unexpected original window");
            if which=="occurrence"{
                ensure!(report["Occurrence"]["ConfirmationInside"]==case["confirmationInside"] &&
                    report["Occurrence"]["ExtractionInside"]==case["extractionInside"],"Incorrect occurrence boundaries");
            }
        }
    }
    Ok(json!({"Label":label,"report":report}))
}
