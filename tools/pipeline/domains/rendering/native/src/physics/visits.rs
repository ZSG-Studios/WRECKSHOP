use super::*;
use std::collections::BTreeMap;

pub(super) const FIELDS: [&str; 12] = [
    "beginOffsetNs", "collectEndOffsetNs", "prepareEndOffsetNs", "exchangeEndOffsetNs",
    "decideEndOffsetNs", "simulateEndOffsetNs", "writeback2dEndOffsetNs", "step3dEndOffsetNs",
    "writeback3dEndOffsetNs", "finishEndOffsetNs", "publishEndOffsetNs", "endOffsetNs",
];

fn probe(s: &V, context: &V) -> Result<f64> {
    for (key, expected) in [("contextEntity","Context"),("probeEntity","Probe")] {
        ensure!(n(s,key)? == n(context,expected)?, "probe differs in {expected}");
    }
    let handle = s["bodyHandle"].as_array().context("missing body handle")?;
    ensure!(handle.len() == 2 && handle.iter().all(|v| v.as_u64().is_some_and(|x| x <= u32::MAX.into()))
        && context["BodyHandle"] == s["bodyHandle"], "stale body handle");
    n(s,"lastReportedSubsteps")?;
    s["xMetres"].as_f64().filter(|x| x.abs() <= 128.).context("invalid probe coordinate")
}

fn order(values: &[u64], what: &str) -> Result<()> {
    ensure!(values.is_sorted(), "{what} phase order reversed");
    Ok(())
}

#[derive(Default)]
pub(super) struct Probes([Option<f64>;2]);

impl Probes {
    pub(super) fn verify(&mut self, row:&V, ticks:&BTreeMap<u64,&V>, contexts:&V) -> Result<()> {
        let phases = row["fixedPhases"].as_array().context("missing phases")?;
        let base = n(row,"committedBefore")?;
        ensure!(base.checked_add(phases.len() as u64) == Some(n(row,"committedAfter")?), "H11 per-tick fixed phases unavailable");
        let mut last = n(row,"fixedBeforeOffsetNs")?;
        let limit = n(row,"fixedAfterOffsetNs")?;
        order(&[n(row,"receiveEndOffsetNs")?,last,limit,n(row,"sendEndOffsetNs")?,n(row,"updateEndOffsetNs")?], "H11 update")?;
        ensure!(row["probeArmed"] == true,"H11 solve probes unavailable");
        ensure!(
            n(&contexts["2d"], "Context")? != n(&contexts["3d"], "Context")?,
            "H11 2D and 3D solve probes use the same context"
        );
        ensure!(
            n(&contexts["2d"], "Probe")? != n(&contexts["3d"], "Probe")?,
            "H11 2D and 3D solve probes use the same entity"
        );
        for (i,dim) in ["2d","3d"].into_iter().enumerate() {
            let x = probe(&row[format!("probeBefore{dim}")], &contexts[dim])?;
            ensure!(self.0[i].is_none_or(|prev| prev == x), "H11 {dim} moved between updates");
            self.0[i] = Some(x);
        }
        for (j,p) in phases.iter().enumerate() {
            let visit = j as u64 + 1;
            let tick = base + visit;
            ensure!(n(p,"visit")? == visit && n(p,"tick")? == tick &&
                n(p,"timelineTick")? == (n(row,"timelineBefore")?+visit) % (1u64<<32), "H11 fixed phase source identity differs");
            for k in FIELDS {
                let at = n(p,k)?;
                ensure!(at >= last && at <= limit, "H11 fixed phase order differs");
                last = at;
            }
            order(&[n(p,"simulateEndOffsetNs")?,n(&p["probeBefore2d"],"offsetNs")?,
                n(&p["probeAfter2d"],"offsetNs")?,n(p,"writeback2dEndOffsetNs")?,
                n(&p["probeBefore3d"],"offsetNs")?,n(&p["probeAfter3d"],"offsetNs")?,
                n(p,"step3dEndOffsetNs")?,n(p,"writeback3dEndOffsetNs")?], "H11 solve bracket")?;
            for (i,dim) in ["2d","3d"].into_iter().enumerate() {
                let x = probe(&p[format!("probeBefore{dim}")]["sample"], &contexts[dim])?;
                let sample = &p[format!("probeAfter{dim}")]["sample"];
                let y = probe(sample,&contexts[dim])?;
                ensure!(Some(x) == self.0[i], "{dim} moved outside the solve bracket");
                ensure!((y-x-0.010).abs() <= 0.001, "{dim} displacement is not one fixed integration");
                ensure!(sample["lastReportedSubsteps"] == 1, "H11 {dim} solve count differs");
                self.0[i] = Some(y);
            }
            let due = n(row,"due")?;
            let original = ticks.get(&tick).context("H11 original tick recorder disagrees with the authority driver")?;
            ensure!(n(original,"completed")? == tick && n(original,"scheduled")? == due &&
                Some(n(original,"debt")?) == due.checked_sub(tick), "H11 original tick recorder disagrees with the authority driver");
        }
        for (i,dim) in ["2d","3d"].into_iter().enumerate() {
            let x = probe(&row[format!("probeAfter{dim}")],&contexts[dim])?;
            ensure!(Some(x) == self.0[i], "H11 {dim} moved outside the final solve bracket");
        }
        Ok(())
    }
}
