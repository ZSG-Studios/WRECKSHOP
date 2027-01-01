//! H11 driver, fixed integrations and independent client occurrence evidence.
use anyhow::{bail, ensure, Context, Result};
use serde_json::{json, Value as V};
use crate::strict::{self, text};
use std::{path::Path, collections::BTreeMap};

mod visits;
mod capture;
mod fixtures;

fn n(v:&V, k:&str) -> Result<u64> {
    v[k].as_u64().with_context(|| format!("Expected unsigned integer for {k}"))
}
fn clock(row:&V) -> Result<u64> {
    let d = &row["driver"];
    let elapsed = n(d,"sampleNs")?.checked_sub(n(d,"clockOriginNs")?)
        .and_then(|x| x.checked_sub(d["pausedElapsedNs"].as_u64()?)).context("invalid active origin")?;
    let units = elapsed as u128 * 60;
    let remainder = (units % 1_000_000_000) as u64;
    ensure!(n(row,"due")? as u128 == units/1_000_000_000 && n(row,"fixedOverstepAfterNs")? == remainder/60,
        "H11 absolute clock or fixed overstep differs");
    Ok(remainder)
}
fn solo(p:&V,r:&V)->Result<V>{
    for row in [p,r] {
        let d=&row["driver"];
        ensure!(row["kind"]=="authorityUpdate" && d["sessionMode"]=="Solo" && d["sessionPhase"]=="Open"
            && d["sharedEndpoints"]==0, "Original solo pause and resume observations unavailable");
        clock(row)?;
    }
    ensure!(p["driver"]["admittedVisits"]==0 && p["fixedStarted"]==0 && p["fixedFinished"]==0 &&
        n(p,"committedAfter")?==n(p,"committedBefore")? && n(p,"timelineAfter")?==n(p,"timelineBefore")? &&
        r["committedBefore"]==p["committedAfter"] && r["timelineBefore"]==p["timelineAfter"], "H11 solo pause advanced simulation");
    let (a,b)=(&p["driver"],&r["driver"]);
    let paused=n(b,"sampleNs")?.checked_sub(n(a,"sampleNs")?).context("reversed solo sample")?;
    ensure!(a["paused"]==true && b["paused"]==false && a["clockOriginNs"]==b["clockOriginNs"] &&
        paused>0 && n(b,"pausedElapsedNs")?.checked_sub(n(a,"pausedElapsedNs")?)==Some(paused) &&
        p["due"]==r["due"] && p["fixedOverstepAfterNs"]==r["fixedOverstepAfterNs"], "H11 solo pause owed ticks or changed the fractional carry");
    Ok(json!({"Owed":0,"PausedNs":paused}))
}

fn hold(rows:&[V], original:&[V])->Result<V>{
    let u=&rows[1];
    let mut marked=original.iter().filter(|r| r.get("h11Hold").is_some());
    ensure!(marked.next().is_some_and(|r|std::ptr::eq(r,u)) && marked.next().is_none(),
        "Expected exactly one EN67 hold on the independently designated H11 update");
    let h=&u["h11Hold"];
    let anchor=n(h,"anchorNs")?;
    let start=n(u,"startNs")?;
    let begin=n(h,"beganNs")?;
    let end=n(h,"resumedNs")?;
    ensure!(anchor<=start && start<=begin && end.saturating_sub(begin)>=1_000_000_000 &&
        end-start<=n(u,"updateEndOffsetNs")?, "Original EN67 hold order or elapsed wait differs");
    ensure!(end-start<=n(u,"fixedBeforeOffsetNs")?, "Original EN67 hold resumes after fixed processing starts");
    ensure!(end-start<=n(u,"receiveEndOffsetNs")?, "Original EN67 hold resumes after receive completed");
    let residual=end-anchor-1_000_000_000;
    let advance=n(&rows[2]["driver"],"sampleNs")?-n(&u["driver"],"sampleNs")?;
    ensure!(advance>=residual, "Next H11 driver sample omits real hold residual time");
    Ok(json!({"WaitNs":end-begin,"ResidualNs":residual,"NextAdvanceNs":advance}))
}

fn adjacent_update_starts(rows: &[V]) -> Result<()> {
    for pair in rows.windows(2) {
        let previous = &pair[0];
        let next = &pair[1];
        let previous_start = n(previous, "startNs")?;
        let previous_end = previous_start
            .checked_add(n(previous, "updateEndOffsetNs")?)
            .context("H11 previous update end overflow")?;
        let next_start = n(next, "startNs")?;
        let interval = n(next, "startIntervalNs")?;
        ensure!(
            next_start >= previous_end
                && interval > 0
                && next_start.checked_sub(previous_start) == Some(interval),
            "H11 adjacent update timing differs"
        );
    }
    Ok(())
}

struct Window<'a> {
    control:&'a V, contexts:&'a V, header:&'a V,
    authority:&'a [V], client:&'a [V],
}
impl Window<'_>{
    fn verify(&self, rows:&[V], original:&[V])->Result<V>{
        let c=self.control;
        ensure!(rows.len()>=3 && text(c,"ObservationRef").is_ok() &&
            [self.authority,self.client].iter().all(|stream|stream.last().is_some_and(|v|v["kind"]=="end" && v["droppedRecords"]==0)),
            "Original H11 control or complete client capture unavailable");
        let host=n(c,"AuthorityProcess")?;
        let peer=n(c,"ClientProcess")?;
        ensure!(host>0 && peer>0 && host!=peer && n(c,"Run")?>0 && n(c,"Session")?>0,"Invalid H11 producer IDs");
        for (header,process,role) in [(self.header,host,""),(&self.authority[0],host,"authority"),(&self.client[0],peer,"client")]{
            ensure!(header["schemaVersion"]==1 && (if role.is_empty(){header["kind"]=="authorityUpdateCapture"}
                else {header["kind"]=="capture" && header["role"]==role}) &&
                header["runId"]==c["Run"] && header["sessionId"]==c["Session"] && header["process"]==process,
                "H11 cross-role producer identities differ");
        }
        let mut ticks=BTreeMap::new();
        for t in self.authority.iter().filter(|t| t["kind"]=="tick"){
            ensure!(ticks.insert(n(t,"tick")?,t).is_none(),"Duplicate original tick identity");
        }
        let mut probes=visits::Probes::default();
        let first=&rows[0];
        for (i,row) in rows.iter().enumerate(){
            let d=&row["driver"];
            ensure!(row["kind"]=="authorityUpdate" && d["sessionPhase"]=="Open","Original driver samples unavailable");
            let rem=clock(row)?;
            ensure!(d["sessionMode"]=="Shared" && d["paused"]==false && n(d,"sharedEndpoints")?>0 &&
                d["clockOriginNs"]==first["driver"]["clockOriginNs"] && d["pausedElapsedNs"]==first["driver"]["pausedElapsedNs"],
                "H11 shared driver mode or pause differs");
            let from=n(row,"committedBefore")?;
            let to=n(row,"committedAfter")?;
            let due=n(row,"due")?;
            let before=u32::try_from(n(row,"timelineBefore")?)?;
            let after=u32::try_from(n(row,"timelineAfter")?)?;
            ensure!(Some(after.wrapping_sub(before) as u64)==to.checked_sub(from), "H11 Lightyear visits and commits disagree");
            let visits=to-from;
            ensure!(to<=due && visits==n(d,"admittedVisits")? && visits==n(row,"fixedStarted")? && visits==n(row,"fixedFinished")?,
                "H11 clock debt or fixed visits do not reconcile");
            ensure!(visits==(due-from).min(8),"H11 shared driver admission differs from the eight-tick cap");
            if i>0 {
                let prev=&rows[i-1];
                ensure!(Some(n(row,"update")?)==n(prev,"update")?.checked_add(1) && from==n(prev,"committedAfter")? &&
                    row["timelineBefore"]==prev["timelineAfter"] && due>=n(prev,"due")? &&
                    n(d,"sampleNs")?>=n(&prev["driver"],"sampleNs")? && n(row,"fixedOverstepBeforeNs")?==n(prev,"fixedOverstepAfterNs")?,
                    "H11 original authority updates are discontinuous");
            } else { ensure!(rem==0 && due==to, "invalid H11 opening debt"); }
            probes.verify(row,&ticks,self.contexts)?;
        }
        let stall=&rows[1];
        let tail=rows.last().unwrap();
        ensure!(n(stall,"update")?==n(c,"StallUpdate")? &&
            n(&stall["driver"],"sampleNs")?-n(&first["driver"],"sampleNs")?==1_000_000_000 &&
            n(stall,"due")?-n(first,"due")?==60 && stall["committedAfter"]!=stall["due"] && tail["committedAfter"]==tail["due"],
            "Original one-second H11 stall and debt repayment unavailable");
        let timing=hold(rows,original)?;
        let key=n(c,"ClientFrame")?;
        let tick=n(c,"ConfirmedTick")?;
        let mut frames=self.client.iter().filter(|v|v["kind"]=="frame" && v["frame"]==key);
        let f=frames.next().context("Original affected H11 client frame unavailable")?;
        ensure!(frames.next().is_none() && f["confirmedTick"]==tick,"Original affected H11 client frame unavailable");
        let x=&c["ClientExtraction"];
        ensure!(x["Status"]=="queued" && !text(x,"SourceRef")?.eq_ignore_ascii_case(text(c,"ObservationRef")?) &&
            x["Process"]==peer && x["Pf1Frame"]==key && x["ConfirmedTick"]==tick && x["Epoch"]==n(f,"epoch")? &&
            x["BevyFrame"].is_u64(), "Original H11 frame and render-extraction association unavailable");
        let driver = &first["driver"];
        let aligned_open_elapsed = n(driver, "sampleNs")?
            .checked_sub(n(driver, "clockOriginNs")?)
            .context("invalid H11 aligned Open sample")?;
        Ok(json!({
            "Scope": "h11-hold-and-recovery",
            "AdjacentUpdateStartsVerified": adjacent_update_starts(rows).is_ok(),
            "FirstUpdate": n(first, "update")?,
            "LastUpdate": n(tail, "update")?,
            "CommittedBefore": n(first, "committedBefore")?,
            "CommittedAfter": n(tail, "committedAfter")?,
            "AlignedTick": n(first, "committedAfter")?,
            "AlignedOpenElapsedNs": aligned_open_elapsed,
            "AlignedPausedElapsedNs": n(driver, "pausedElapsedNs")?,
            "Owed": 60,
            "CatchupArrivals": n(tail, "due")? - n(stall, "due")?,
            "FinalDebt": 0,
            "Hold": timing,
        }))
    }
}
pub fn run(id:&str, case:&V, _: &V, work:&Path)->Result<V>{ fixtures::run(id,case,work) }
pub fn public(binding: &V) -> Result<V> {
    let report = capture::public(binding)?;
    ensure!(
        report["AlignedTick"] == 1800
            && report["AlignedOpenElapsedNs"] == 30_000_000_000_u64
            && report["AlignedPausedElapsedNs"] == 0,
        "H11 hold is not at the authored Open +30-second fence"
    );
    ensure!(
        report["AdjacentUpdateStartsVerified"] == true,
        "H11 adjacent update timing unavailable or inconsistent"
    );
    ensure!(
        report["Occurrence"]["OriginalPreHoldBaseline"].is_object(),
        "Original H11 A baseline before the aligned hold is unavailable"
    );
    // A can confirm the recovery tick only after the Host commits it. An offer
    // at or beyond that tick therefore follows recovery without comparing clocks.
    let offer = &report["Occurrence"]["FirstStockOffer"];
    ensure!(
        offer.is_object(),
        "Original H11 A first stock offer is unavailable"
    );
    ensure!(
        n(offer, "ConfirmedTick")? >= n(&report, "CommittedAfter")?,
        "Original H11 A first stock offer precedes recovery"
    );
    Ok(report)
}
