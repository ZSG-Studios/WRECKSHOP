//! Independent PF1 controls. JSON case selectors retain the original LIVE-01 labels.
mod controls;
mod fixtures;
mod presentmon_fixture;
mod presentmon_intervals;
mod presentmon_refusals;
mod steady_host_pin;

use crate::timing;
use anyhow::{Result, ensure};
use fixtures::{Fixtures, edit};
use serde_json::{Value, json};
use std::path::Path;

thread_local! { static FIXTURES: Fixtures = Fixtures::new(); }

fn exercise(id: &str, label: &str, fixtures: &Fixtures) -> Result<Value> {
    let mut manifest = fixtures.manifest.clone();
    let mut changes: [Option<Vec<String>>; 3] = Default::default();
    let [server, a, b] = &fixtures.lines;
    match (id, label) {
        ("baseline", "baseline") => {}
        ("missing-footer", "noFooter") => changes[0] = Some(server[..server.len()-1].to_vec()),
        ("reported-writer-gap", "writerGap") => {
            let mut rows = server.clone();
            rows[21] = json!({"kind":"gap","firstSequence":21,"lastSequence":21}).to_string();
            rows[3602] = json!({"kind":"end","attempted":3601,"written":3600,"droppedRecords":1}).to_string();
            changes[0] = Some(rows);
        }
        ("hidden-sequence-gap", "hiddenGap") => {
            controls::check_gap(&manifest, server)?;
            let mut rows = server.clone();
            rows.remove(21);
            changes[0] = Some(rows);
        }
        ("wrong-process", "wrongProcess") => {
            controls::check_header(&manifest, &b[0])?;
            changes[2] = Some(a.clone());
        }
        ("duplicate-frame", "duplicateFrame") => {
            let mut rows = b.clone();
            edit(&mut rows, 101, json!({"frame":999}))?;
            changes[2] = Some(rows);
        }
        ("missing-presentation", "withheldPresentation") => {
            let mut rows = b.clone();
            edit(&mut rows, 101, json!({"presentIntervalNs":{"unavailable":"unsupported"}}))?;
            controls::check_partial(&manifest, &rows)?;
            changes[2] = Some(rows);
        }
        ("insufficient-input", "insufficientInput") => manifest["clients"][1]["inputSamples"] = json!(3),
        ("latency-miss", "latencyMiss") => {
            let mut rows = b.clone();
            edit(&mut rows, 101, json!({"inputToVisibleNs":{"value":151000000}}))?;
            changes[2] = Some(rows);
        }
        ("wrong-extent", "wrongExtent") => {
            controls::check_shape(&manifest, &b[101])?;
            let mut rows = b.clone();
            edit(&mut rows, 101, json!({"renderExtent":{"value":[640,360]}}))?;
            changes[2] = Some(rows);
        }
        ("boundary-debt", "debt") => {
            controls::check_cutoff()?;
            let mut rows = server.clone();
            edit(&mut rows, 3601, json!({"scheduled":4501,"debt":1}))?;
            changes[0] = Some(rows);
        }
        ("slow-authority", "slowAuthority") | ("headroom-miss", "headroomMiss") => {
            let mut rows = server.clone();
            let ns = if label == "slowAuthority" { 16666667 } else { 13333334 };
            for i in 2..=38 { edit(&mut rows, i, json!({"criticalWorkNs":{"value":ns}}))?; }
            changes[0] = Some(rows);
        }
        ("one-second-stall", "oneSecond") => {
            let mut rows = b.clone();
            edit(&mut rows, 101, json!({"presentIntervalNs":{"value":1000000000}}))?;
            changes[2] = Some(rows);
        }
        ("exactly-99-percent", "exactly99") | ("below-99-percent", "below99") => {
            let mut rows = fixtures.deadlines()?.clone();
            if label == "below99" { edit(&mut rows, 38, json!({"presentIntervalNs":{"value":33333334}}))?; }
            changes[2] = Some(rows);
        }
        ("unreviewed-gates", "unreviewed") => manifest["evidence"]["gatesFrozen"] = json!(false),
        ("short-window", "shortWindow") => manifest["clients"][1]["startNs"] = json!(15_100_000_000_u64),
        ("late-tick-inside-window", "lateTickInside") | ("shifted-start-slow-first-tick", "slowFirstTick") => {
            let mut rows = server.clone();
            rows.pop();
            // Two ticks past the window, as a real run records.
            for i in 3601..=3602_u64 {
                rows.push(json!({"kind":"tick","sequence":i+1,
                    "elapsedNs":15_000_000_000_u64 + i * 1_000_000_000 / 60,"tick":900+i,
                    "scheduled":900+i,"completed":900+i,"debt":0,
                    "criticalWorkNs":{"value":8000000}}).to_string());
            }
            rows.push(json!({"kind":"end","attempted":3603,"written":3603,"droppedRecords":0}).to_string());
            manifest["authority"]["firstTick"] = json!(901);
            manifest["authority"]["startNs"] = json!(15_008_333_333_u64);
            if label == "lateTickInside" {
                for i in 2..=38 { edit(&mut rows, i, json!({"criticalWorkNs":{"value":16666667}}))?; }
            } else {
                // Tick 900 is 10 ms late and 901 follows at once, slow. Without the tick
                // check the window holds 902..=4501 and passes.
                edit(&mut rows, 1, json!({"elapsedNs":15_010_000_000_u64}))?;
                edit(&mut rows, 2, json!({"criticalWorkNs":{"value":20000000}}))?;
                manifest["authority"]["startNs"] = json!(15_018_333_333_u64);
            }
            changes[0] = Some(rows);
        }
        ("absent-client-capture", "absentClient") => changes[2] = Some(Vec::new()),
        _ => anyhow::bail!("Unknown PF1 fixture or mismatched legacy label {id}/{label}."),
    }
    timing::check_manifest(&manifest)?;
    let roles: [Value; 3] = std::array::from_fn(|i| fixtures.observe(&manifest, i, changes[i].as_deref()));
    timing::report(&manifest,roles)
}

pub fn run(id: &str, case: &Value, inputs: &Value, work: &Path) -> Result<Value> {
    ensure!(inputs.as_object().is_some_and(|map| map.is_empty()), "rendering-performance takes no external inputs.");
    ensure!(case["id"] == id && case["source"] == "tools/pipeline/domains/rendering/native/src/performance.rs",
        "PF1 fixture source or identity differs.");
    let label = crate::strict::text(case, "selector")?;
    if id == "steady-host-trace-closure" {
        ensure!(label == id, "Mismatched Steady host trace selector.");
        return FIXTURES.with(|fixtures| steady_host_pin::exercise(fixtures, work));
    }
    let presentmon_check: Option<fn() -> Result<()>> = match id {
        "presentmon-intervals" => Some(presentmon_intervals::check),
        "presentmon-refusals" => Some(presentmon_refusals::check),
        _ => None,
    };
    if let Some(check) = presentmon_check {
        ensure!(label == id, "Mismatched PresentMon selector.");
        check()?;
        return Ok(json!({"control": id}));
    }
    if let Some(reader) = id.strip_prefix("failed-run-") {
        ensure!(label == id, "Mismatched failed-run selector.");
        return crate::run_result::exercise(reader, work);
    }
    let report = FIXTURES.with(|fixtures| exercise(id, label, fixtures))?;
    if id == "baseline" {
        timing::snapshot::check_cached_input_control(work)?;
    }
    let server = &report["headlessServer"];
    let clients = &report["normalClient"];
    let a = &clients["processes"][0];
    let b = &clients["processes"][1];
    let actual = json!({"authority":server["verdict"], "client":clients["verdict"],
        "authorityReason":server["reason"], "clientReason":b["reason"]});
    ensure!(actual == case["expected"] && b["verdict"] == clients["verdict"]
        && a["verdict"] == if label == "unreviewed" { "Unavailable" } else { "Pass" },
        "{label} expected {} but observed {actual}.", case["expected"]);
    ensure!(report["crowdedClient"]["verdict"] == "Unavailable"
        && report["stretch"].as_object().is_some_and(|grades|
            grades.len() == 5 && grades.values().all(|grade| grade["verdict"] == "Unavailable")),
        "PF1 fixture unexpectedly credited a crowded or stretch workload.");
    match label {
        "baseline" => ensure!(server["window"]["completed"] == 3600 && server["headroomTarget"] == "Pass"
            && b["metrics"]["gpuTimeNs"]["unavailable"]["unsupported"] == 3600, "Unexpected baseline timing counts."),
        "headroomMiss" => ensure!(server["headroomTarget"] == "Fail", "Expected separate headroom failure."),
        "oneSecond" => {
            let ledger = &b["stallLedger"];
            ensure!(ledger.as_array().is_some_and(|rows| rows.len() == 1)
                && ledger[0]["source"] == "presentIntervalNs" && ledger[0]["id"] == 1000
                && ledger[0]["durationNs"] == 1_000_000_000, "One-second stall is missing or incorrectly attributed.");
        }
        "exactly99" => ensure!(b["onTime"] == 3564, "Unexpected 99% boundary count."),
        "below99" => ensure!(b["onTime"] == 3563, "Unexpected below-99% count."),
        _ => {}
    }
    Ok(json!({"label":label, "synthetic":true, "observed":actual, "report":report}))
}
