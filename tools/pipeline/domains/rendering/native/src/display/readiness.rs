mod fixture;

use super::{digest, integer, plan, positive, recipient, refusal};
use anyhow::{Context, Result, ensure};
use fixture::Fixture;
use serde_json::{Value, json};
use std::path::Path;

fn read(f: &Fixture, plan: &Value) -> Result<Option<Value>> {
    ensure!(f.mode == "Full" && f.phases.last().is_some_and(|p| p["signal"] == "b-first-join"),
        "Full display binding out of phase");
    let host = f.original("Host")?;
    let a = f.original("A")?;
    let b = f.original("B")?;
    let baseline_a = recipient::baseline(&f.root, a, &f.phases)?;
    let baseline_b = recipient::baseline(&f.root, b, &f.phases)?;
    let mut records = Vec::new();
    for line in recipient::lines(&f.root.join(&host.trace), usize::MAX)? {
        let row = crate::strict::parse(&line).context("Malformed complete JSON row")?;
        records.push(row);
    }
    let (header, rows) = records.split_first().context("Missing Host header")?;
    recipient::header(header, host.identity, 9, true)?;
    for (i, row) in rows.iter().enumerate() {
        let kind = row["kind"].as_str().context("Missing authority row kind")?;
        ensure!(!matches!(kind, "" | "authorityCapture" | "end") && row["sequence"].as_u64() == Some(i as u64 + 1),
            "D29 authority source order differs");
    }
    let anchor = positive(&plan["AnchorTick"], "anchor")?;
    let source = 1300;
    ensure!(anchor - source == 2700, "Full display base differs");
    plan::check_binding(plan, anchor)?;
    let base: Vec<_> = rows.iter().filter(|r| r["kind"] == "laneCommit" && r["tick"] == source
        && r["snapshotStatus"] == "observed").collect();
    ensure!(base.len() == 1, "Missing or duplicate Full display base commit");
    let body = positive(&base[0]["snapshot"]["bodyId"], "base body")?;
    let original_a = recipient::bind(rows, a, &baseline_a, body, anchor, None)?.context("Missing original A")?;
    let Some(original_b) = recipient::bind(rows, b, &baseline_b, body, anchor, Some(&original_a))? else {
        return Ok(None);
    };
    ensure!(host.identity != a.identity && host.identity != b.identity, "Aliased host and client");
    let requests = plan["FullDisplay"]["Requests"].as_array().context("Missing schedule")?;
    let wakes: Vec<_> = requests.iter().map(|r| r["WakeTick"].clone()).collect();
    let fences: Vec<_> = requests.iter().map(|r| r["BeforeTick"].clone()).collect();
    Ok(Some(json!({
        "Expected":{"run":"9","session":"9","host":host.identity,"viewer_b":original_b["Player"],
                    "anchor":anchor,"fences":fences,"trigger_ticks":wakes},
        "Admission":{"run":"9","session":"9","host":host.identity,"player":original_b["Player"],
                     "tick":original_b["AdmissionTick"],"sequence":original_b["AdmissionSequence"]},
        "Audiences":{"A":original_a,"B":original_b},
        "Sources":{"Authority":host.trace,"ClientHeaders":[a.trace,b.trace],"Phases":f.phases,
                   "BodyId":body,"BaseSequence":base[0]["sequence"],"AnchorSourceTick":source,"AnchorLeadTicks":2700}
    })))
}

// Only time and the writer's next operation are scripted. Each read uses a
// fresh bounded snapshot, so neither a stale A nor a partial B row can pass.
struct Clock<'a> {
    samples: std::slice::Iter<'a, Value>,
    checks: i64,
    limit: i64,
    waits: i64,
    last: Option<i64>,
}

impl Clock<'_> {
    fn observe(&mut self, wake: i64) -> Result<()> {
        self.checks += 1;
        ensure!(self.checks <= self.limit, "Session deadline expired");
        let sample = self.samples.next().context("Unexpected fake Host tick request")?;
        let now = positive(sample, "host tick")?;
        ensure!(now < wake && self.last.is_none_or(|prev| now >= prev),
            "Full display baseline evidence is unavailable before the original wake");
        self.last = Some(now);
        Ok(())
    }
}

fn wait(id: &str, clock: &mut Clock<'_>, fixture: &mut Fixture, plan: &Value) -> Result<Value> {
    let wake = plan::tick(positive(&plan["AnchorTick"], "anchor")?, 1240)?;
    loop {
        clock.observe(wake)?;
        let binding = read(fixture, plan)?;
        clock.observe(wake)?;
        if let Some(value) = binding { return Ok(value); }
        ensure!(clock.waits < 2, "Unexpected fake wait");
        clock.waits += 1;
        fixture.after_wait(id)?;
    }
}

pub(super) fn exercise(id: &str, case: &Value, work: &Path) -> Result<Value> {
    let plan = plan::materialize(work, 4000)?;
    let original = serde_json::to_vec(&plan)?;
    let mut fixture = Fixture::new(id, work)?;
    let mut clock = Clock {
        samples: case["ticks"].as_array().context("Expected tick schedule")?.iter(),
        limit: positive(&case["watchdog"], "watchdog")?,
        checks: 0, waits: 0, last: None,
    };
    let result = wait(id, &mut clock, &mut fixture, &plan);
    ensure!(clock.waits == integer(&case["waits"], "waits")?, "Unexpected retry count for {id}");
    ensure!(serde_json::to_vec(&plan)? == original, "Pinned plan changed");
    let mut evidence = json!({"checks":clock.checks,"waits":clock.waits,"lastHostTick":clock.last,
        "planSha256":digest(&original),"source":"host.jsonl"});
    if matches!(id, "readiness-complete" | "readiness-partial-publication" | "readiness-delayed-admission") {
        ensure!(case["refusal"].is_null(), "Positive case cannot expect a refusal");
        let binding = result?;
        ensure!(binding["Expected"]["host"] == 100 && binding["Expected"]["session"] == "9"
            && binding["Expected"]["viewer_b"] == 72 && binding["Audiences"]["A"]["Process"] == 101
            && binding["Audiences"]["B"]["Process"] == 102 && binding["Admission"]["tick"] == 4750
            && binding["Admission"]["sequence"] == 4 && binding["Audiences"]["B"]["BaselinePublication"] == 5
            && binding.get("Accepted").is_none(), "Original B binding differs");
        evidence["binding"] = binding;
    } else {
        let reason = case["refusal"].as_str().context("Missing readiness refusal")?;
        evidence["refusal"] = json!(refusal(result, reason)?);
    }
    Ok(evidence)
}
