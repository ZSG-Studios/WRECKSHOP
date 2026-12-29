//! PF1 evidence shared by synthetic refusal controls and the live-manifest route.
pub(crate) mod capture;
pub(crate) mod grades;
mod snapshot;

use anyhow::{Context, Result, ensure};
use capture::number;
use serde_json::{Value, json};
use std::path::Path;

pub(crate) fn outside_stage_one() -> Value {
    json!({
        "crowdedClient":{"verdict":"Unavailable","reason":"Crowded yard workload is outside Stage 1."},
        "stretch":{
            "PERF-01":{"verdict":"Unavailable","reason":"No 128-builder WAN yard workload."},
            "PERF-02":{"verdict":"Unavailable","reason":"No matching PERF-01 server workload."},
            "PERF-03":{"verdict":"Unavailable","reason":"No qualified 1440p/144 Hz normal-play workload."},
            "PERF-04":{"verdict":"Unavailable","reason":"No matching PERF-01 crowded client workload."},
            "PERF-05":{"verdict":"Unavailable","reason":"No matched core and addon scaling trials."}
        }
    })
}

pub(crate) fn spec(manifest: &Value, index: usize) -> &Value {
    if index == 0 { &manifest["authority"] } else { &manifest["clients"][index - 1] }
}

pub(crate) fn check_manifest(manifest: &Value) -> Result<()> {
    ensure!(number(manifest, "schemaVersion")? == 1 && manifest["scope"] == "windows-live"
        && matches!(manifest["clientProfile"].as_str(), Some("minimum" | "target"))
        && manifest["authority"].is_object()
        && manifest["clients"].as_array().is_some_and(|a| a.len() == 2)
        && manifest["evidence"].is_object(), "Invalid Stage 1 performance manifest.");
    ensure!(number(manifest, "runId")? > 0 && number(manifest, "sessionId")? > 0,
        "Expected positive run and session identities.");
    let mut processes = std::collections::HashSet::new();
    for index in 0..3 {
        let role = spec(manifest, index);
        ensure!(role["path"].as_str().is_some_and(|p| !p.trim().is_empty())
            && number(role, "process")? > 0 && processes.insert(number(role, "process")?)
            && number(role, "startNs")? >= 15_000_000_000,
            "Invalid capture path, process identity or window start.");
        if index != 0 {
            ensure!(number(role, "epoch")? > 0 && number(role, "inputSamples")? > 0,
                "Client epoch and frozen input sample count must be positive.");
            number(role, "qualityProfile")?;
        }
    }
    Ok(())
}

fn collect(manifest: &Value, index: usize, text: &str, out: &mut Value) -> Result<()> {
    let role = spec(manifest, index);
    let authority = index == 0;
    let target = manifest["clientProfile"] == "target";
    let capture = capture::read(text, manifest, role, authority)?;
    if authority { out["headroomTarget"] = json!("Unavailable"); }
    if !capture.finished {
        out["reason"] = json!("Capture is missing its completion footer.");
        return Ok(());
    }
    out["droppedRecords"] = json!(capture.dropped);
    out["gaps"] = Value::Array(capture.gaps);
    if capture.dropped != 0 {
        out["reason"] = json!("Capture contains dropped records.");
        return Ok(());
    }
    let start = number(role, "startNs")?;
    let limit = if authority { 16_666_667 } else if target { grades::TARGET_LIMIT } else { grades::MINIMUM_LIMIT };
    out["stallLedger"] = Value::Array(grades::stalls(&capture.rows, start, authority)?);
    let Some(window) = capture::window(&capture.rows, start, limit) else {
        out["reason"] = json!("The fixed 60-second window is not covered.");
        return Ok(());
    };
    let mut required = vec!["gatesFrozen","workloadVerified","artifactsMatched",
        "functionalRecoveryPassed","timingIsolationVerified"];
    if !authority { required.extend(["presentationVerified","inputToVisibleVerified"]); }
    required.retain(|&key| manifest["evidence"][key] != true);
    if !required.is_empty() {
        out["reason"] = json!(format!("Independent prerequisite evidence missing: {}.", required.join(", ")));
        return Ok(());
    }
    if authority { grades::authority(&window, out) } else { grades::client(&window, role, target, out) }
}

pub(crate) fn prepare(manifest: &Value, index: usize, text: &str) -> Value {
    let mut out = json!({"process":spec(manifest,index)["process"],"verdict":"Unavailable","reason":""});
    if let Err(error) = collect(manifest, index, text, &mut out) {
        out["verdict"] = json!("Fail");
        out["reason"] = json!(error.to_string());
    }
    out
}

pub(crate) fn report(manifest:&Value,mut roles:[Value;3])->Result<Value>{
    for (index, role) in roles.iter_mut().enumerate() {
        if role["verdict"] == "Ready" {
            grades::finish(role, index == 0, manifest["clientProfile"] == "target")?;
        }
    }
    let [server, a, b] = roles;
    let verdict = if a["verdict"] == "Fail" || b["verdict"] == "Fail" { "Fail" }
        else if a["verdict"] == "Unavailable" || b["verdict"] == "Unavailable" { "Unavailable" }
        else { "Pass" };
    let mut report = outside_stage_one();
    report["headlessServer"] = server;
    report["normalClient"] = json!({"verdict":verdict,"processes":[a,b]});
    for key in ["schemaVersion","runId","sessionId","scope","clientProfile"] {
        report[key]=manifest[key].clone();
    }
    Ok(report)
}

pub(crate) fn from_manifest(path:&Path)->Result<Value>{
    let data=std::fs::read_to_string(path)?;
    let manifest=crate::strict::parse(data.trim_start_matches('\u{feff}'))?;
    check_manifest(&manifest)?;
    let mut rows=Vec::new();
    for index in 0..3 {
        let role=spec(&manifest,index);
        let path=crate::strict::text(role,"path")?;
        let row=match std::fs::read_to_string(path) {
            Ok(wire)=>prepare(&manifest,index,&wire),
            Err(e) if e.kind()==std::io::ErrorKind::NotFound=>prepare(&manifest,index,""),
            Err(_)=>json!({"process":role["process"],"verdict":"Fail","reason":"Capture read failed."}),
        };
        rows.push(row);
    }
    report(&manifest,rows.try_into().map_err(|_|anyhow::anyhow!("Incomplete performance roles"))?)
}

pub fn run(id: &str, case: &Value, inputs: &Value, work: &Path) -> Result<Value> {
    ensure!(case["id"] == id && case["source"] == "tools/pipeline/domains/rendering/native/src/timing.rs",
        "PF1 timing case source or identity differs.");
    let selected: &[usize] = match (id, case["selector"].as_str()) {
        ("authority-timing", Some("headlessServer")) => &[0],
        ("client-timing", Some("normalClient")) => &[1, 2],
        _ => anyhow::bail!("Unknown timing selector {id}."),
    };
    let path = inputs["ManifestPath"].as_str().filter(|p| !p.trim().is_empty())
        .context("rendering-timing requires exactly one ManifestPath.")?;
    ensure!(inputs.as_object().is_some_and(|fields| fields.len() == 1),
        "rendering-timing requires exactly one ManifestPath.");
    snapshot::review(Path::new(path), id, selected, work)
}
