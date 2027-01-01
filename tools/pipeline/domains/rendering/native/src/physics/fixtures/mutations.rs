use super::*;

pub(super) fn pause(id:&str)->Result<V>{
    let mut a=update(1,100,0,0,0);
    let mut b=update(2,1000000100,0,0,0);
    for r in [&mut a,&mut b] {
        r["driver"]["sessionMode"]=json!("Solo");
        r["driver"]["sharedEndpoints"]=json!(0);
        r["fixedOverstepAfterNs"]=json!(100);
    }
    a["driver"]["paused"]=json!(true);
    b["driver"]["pausedElapsedNs"]=json!(1000000000);
    match id {
        "solo-pause-carry"=>{},
        "solo-pause-fixed-work"=>a["fixedStarted"]=json!(1),
        "solo-carry-mismatch"=>b["fixedOverstepAfterNs"]=json!(101),
        "false-solo-endpoint-debt"=>{a["due"]=json!(1);b["due"]=json!(1);}
        _=>bail!("Unknown solo control"),
    }
    solo(&a,&b)
}

impl Fixture{
    pub(super) fn mutate(&mut self,id:&str)->Result<()> {
        let rows=&mut self.updates;
        let h=rows[1]["h11Hold"].clone();
        let c=&mut self.control;
        let client=&mut self.client;
        let host=&mut self.authority;
        match id {
            "shared-ticks-carry-and-recovery"|"responsive-client-during-hold"|"delayed-confirmation"|
            "hold-residual-and-arrival"|"closed-recovery"|"hold-inside"|"original-capture-loss"=>{},
            "missing-injection"=>*c=json!({}),
            "foreign-client-frame"=>c["ClientFrame"]=json!(78),
            "timeline-count"=>rows[1]["timelineAfter"]=json!(67),
            "false-tick-debt"=>host[9]["debt"]=json!(51),
            "intermediate-tick-debt"=>host[10]["debt"]=json!(51),
            "adjacent-timeline-offset"=>{rows[2]["timelineBefore"]=json!(69);rows[2]["timelineAfter"]=json!(77);}
            "adjacent-overstep"=>rows[2]["fixedOverstepBeforeNs"]=json!(1),
            "fixed-phase-order"=>rows[2]["fixedPhases"][1]["endOffsetNs"]=json!(1),
            "missing-3d-solve"=>rows[2]["fixedPhases"][1]["probeAfter3d"]["sample"]["lastReportedSubsteps"]=json!(0),
            "unexpected-recovery-pause"=>rows[3]["driver"]["paused"]=json!(true),
            "foreign-capture-identity"=>client[0]["process"]=json!(5),
            "dropped-render-association"=>c["ClientExtraction"]["Status"]=json!("dropped"),
            "cached-translation"|"stationary-2d-interior-visit"|"stationary-3d-interior-visit"=>{
                let dim=if id=="stationary-3d-interior-visit"{"3d"}else{"2d"};
                let p=&mut rows[2]["fixedPhases"][0];
                p[format!("probeAfter{dim}")]["sample"]["xMetres"]=p[format!("probeBefore{dim}")]["sample"]["xMetres"].clone();
            }
            "substituted-probe"=>rows[2]["fixedPhases"][0]["probeBefore3d"]["sample"]["probeEntity"]=json!(99),
            "missing-hold"|"shifted-hold"=>{
                rows[1].as_object_mut().unwrap().remove("h11Hold");
                if id=="shifted-hold" {rows[2]["h11Hold"]=h;}
            }
            "duplicate-hold"=>rows[0]["h11Hold"]=h,
            "foreign-hold-source"=>self.header["sessionId"]=json!(93),
            "early-hold-stamp"=>rows[1]["h11Hold"]["beganNs"]=json!(6999000000u64),
            "short-hold"=>rows[1]["h11Hold"]["resumedNs"]=json!(8001999999u64),
            "resume-after-update"=>rows[1]["h11Hold"]["resumedNs"]=json!(8005001501u64),
            "missing-hold-residual"=>rows[1]["h11Hold"]["anchorNs"]=json!(6980000000u64),
            "wrapped-anchor"=>rows[1]["h11Hold"]["anchorNs"]=json!([7000000000u64]),
            "changed-original-pin"|"duplicate-hold-after-recovery"=>self.later["h11Hold"]=h,
            "late-fixed-resume"=>rows[1]["h11Hold"]["resumedNs"]=json!(8004010000u64),
            "send-before-fixed"=>rows[2]["sendEndOffsetNs"]=json!(999),
            "extra-solve"=>rows.last_mut().unwrap()["probeAfter3d"]["xMetres"]=json!(1.22),
            "unarmed-solve-probes"=>rows[1]["probeArmed"]=json!(false),
            "underfilled-debt"=>{rows[1]=prepared(5,2000000000,120,60,67,&self.contexts);rows.truncate(3);}
            "hold-earlier-confirmation"=>client[1]["h11Qpc"]=json!(690),
            "hold-later-extraction"=>self.log=self.log.replace("=900","=1010"),
            "hold-foreign-client-source"=>self.scope["ClientRef"]=json!("foreign"),
            "hold-foreign-qpc-domain"=>self.scope["DomainRef"]=json!("other"),
            "hold-missing-owner-binding"=>self.scope=V::Null,
            "hold-absent-frame-stamp"=>{client[2].as_object_mut().unwrap().remove("h11Qpc");}
            "hold-absent-frame-identity"=>{client[2].as_object_mut().unwrap().remove("frame");}
            "hold-frame-after-resume"=>client[2]["h11Qpc"]=json!(1010),
            "hold-different-extraction-key"=>self.log=self.log.replace("(77)","(78)"),
            "hold-different-selected-frame-sequence"=>self.witness["FrameSequence"]=json!(1),
            "hold-different-selected-confirmation-sequence"=>self.witness["ConfirmationSequence"]=json!(2),
            "hold-array-wrapped-confirmation-tick"=>client[1]["tick"]=json!([59]),
            "hold-duplicate-qpc-bracket-outside-recovery"=>self.later["h11BeginQpc"]=json!(701),
            "hold-wrong-current-process"=>client[0]["process"]=json!(8),
            "hold-confirmation-from-future-frame"=>client[1]["frame"]=json!(78),
            "hold-wrong-extraction-screen"=>self.log=self.log.replace("screen=Movement","screen=Blank"),
            "hold-confirmation-after-paused-host-commit"=>{
                client[1]["tick"]=json!(61);client[2]["confirmedTick"]=json!(61);
                self.log=self.log.replace("Some(59)","Some(61)");
                self.witness["ConfirmedTick"]=json!(61);c["ConfirmedTick"]=json!(61);
                c["ClientExtraction"]["ConfirmedTick"]=json!(61);
            }
            "interior-timeline-displaced"=>rows[2]["fixedPhases"][0]["timelineTick"]=json!(70),
            "interior-tick-missing"=>{host.remove(10);}
            "interior-tick-duplicate"=>{host.insert(11,host[10].clone());}
            "extraction-epoch-mismatch"=>c["ClientExtraction"]["Epoch"]=json!(2),
            "extraction-pf1-mismatch"=>c["ClientExtraction"]["Pf1Frame"]=json!(78),
            "resume-after-receive"=>rows[1]["receiveEndOffsetNs"]=json!(1002999999),
            _=>bail!("Unknown H11 mutation {id}"),
        }
        Ok(())
    }
}
