//! PF1 evidence shared by synthetic refusal controls and the live-manifest route.
pub(crate) mod presentmon_health;
pub(crate) mod presentmon_health_readback;
pub(crate) mod cadence;
pub(crate) mod capture;
pub(crate) mod grades;
pub(crate) mod presentation;
pub(crate) mod presentation_pair;
pub(crate) mod presentmon;
pub(crate) mod snapshot;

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
            && (15_000_000_000..=u64::MAX - 60_000_000_000).contains(&number(role, "startNs")?),
            "Invalid capture path, process identity or window start.");
        if index != 0 {
            ensure!(number(role, "epoch")? > 0 && number(role, "inputSamples")? > 0,
                "Client epoch and frozen input sample count must be positive.");
            ensure!(u32::try_from(number(role, "qualityProfile")?).is_ok(),
                "Client qualityProfile exceeds the recorder range.");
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
    let start = number(role, "startNs")?;
    let stalls = grades::stalls(&capture.rows, &capture.gaps, start, authority);
    out["droppedRecords"] = json!(capture.dropped);
    out["gaps"] = Value::Array(capture.gaps);
    if !capture.finished || capture.dropped != 0 {
        match stalls {
            Ok(ledger) => out["stallLedger"] = Value::Array(ledger),
            Err(err) => out["stallLedgerError"] = json!(err.to_string()),
        }
        out["reason"] = json!(if !capture.finished { "Capture is missing its completion footer." }
            else { "Capture contains dropped records." });
        return Ok(());
    }
    let limit = if authority { 16_666_667 } else if target { grades::TARGET_LIMIT } else { grades::MINIMUM_LIMIT };
    out["stallLedger"] = Value::Array(stalls?);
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
    if !authority { return grades::client(&window, role, target, out); }
    if let Some(first) = role.get("firstTick") {
        let first = first.as_u64().context("Expected an unsigned integer for firstTick.")?;
        ensure!(window.rows.first().and_then(|row| row["tick"].as_u64()) == Some(first)
            && window.rows.last().and_then(|row| row["tick"].as_u64()) == first.checked_add(3599),
            "The 60 s window does not hold the declared ticks.");
    }
    grades::authority(&window, out)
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
    let (run,_)=crate::run_result::bound(&manifest["launcherResult"])?;
    let mut rows=Vec::new();
    for index in 0..3 {
        let role=spec(&manifest,index);
        let path=crate::strict::text(role,"path")?;
        crate::run_result::inside(&run,path)?;
        let row=match std::fs::read_to_string(path) {
            Ok(wire)=>prepare(&manifest,index,&wire),
            Err(e) if e.kind()==std::io::ErrorKind::NotFound=>prepare(&manifest,index,""),
            Err(_)=>json!({"process":role["process"],"verdict":"Fail","reason":"Capture read failed."}),
        };
        rows.push(row);
    }
    report(&manifest,rows.try_into().map_err(|_|anyhow::anyhow!("Incomplete performance roles"))?)
}

// Derives the Stage 1 manifest from one closed `live-session --mode=Steady` run.
// It never sets an evidence flag: a reviewer does that.

const WINDOW_OPEN: u64 = 900; // ticks after the anchor; the window holds 901..=4500
const WINDOW_CLOSE: u64 = 4500;
const HALF_TICK_NS: u64 = 8_333_333;

fn read_json(path: &Path) -> Result<(Value, String)> {
    let bytes = std::fs::read(path).with_context(|| format!("Missing steady input {}", path.display()))?;
    let value = crate::strict::parse(std::str::from_utf8(&bytes)?.trim_start_matches('\u{feff}'))?;
    Ok((value, crate::strict::digest(&bytes)))
}

struct Trace {
    path: String,
    run: u64,
    session: u64,
    process: u64,
    origin: i128, // QPC ticks at the recorder origin, midpoint of the two reads
    origin_count: u64,
    origin_gap: u64,
    hz: i128,
    sha256: String, // of the bytes read, written into the manifest
    rows: Vec<Value>,
}

fn trace(run_dir: &Path, stem: &str, authority: bool) -> Result<Trace> {
    let path = run_dir.join(format!("{stem}.trace.jsonl"));
    let text = std::fs::read_to_string(&path).with_context(|| format!("Missing {stem} capture."))?;
    let sha256 = crate::strict::digest(text.as_bytes());
    let first = text.trim_start_matches('\u{feff}').lines().next().context("Empty capture.")?;
    let head = crate::strict::parse(first)?;
    let (run, session, process) =
        (number(&head, "runId")?, number(&head, "sessionId")?, number(&head, "process")?);
    let origin = &head["originQpc"]["value"];
    let (count, gap, hz) = (number(origin, "count")?, number(origin, "gap")?, number(origin, "hz")?);
    ensure!(hz > 0, "Counter frequency is zero.");
    // Same identity, order and footer checks as the grader.
    let manifest = json!({"runId":run, "sessionId":session});
    let capture = capture::read(&text, &manifest, &json!({"process":process}), authority)?;
    // A client with an unfinished or lossy capture keeps its entry, so the server is
    // still graded and the grader reports that client Unavailable.
    ensure!(!authority || (capture.finished && capture.dropped == 0), "{stem} capture is incomplete.");
    Ok(Trace {
        path: path.to_str().context("Capture path is not UTF-8.")?.to_owned(),
        run, session, process,
        origin: i128::from(count) + i128::from(gap / 2),
        origin_count: count,
        origin_gap: gap,
        hz: i128::from(hz),
        sha256,
        rows: capture.rows,
    })
}

// Scripted inputs of one client whose target tick is inside the window.
fn window_inputs(plan: &Value, key: &str, anchor: u64) -> Result<u64> {
    let script = &plan["Scripts"][key];
    let bytes = std::fs::read(crate::strict::text(script, "Path")?)?;
    ensure!(crate::strict::digest(&bytes) == crate::strict::text(script, "Sha256")?,
        "Script {key} differs from the materialized plan.");
    let mut count = 0;
    for line in std::str::from_utf8(&bytes)?.lines() {
        let target: u64 = line.split(' ').nth(1).context("Malformed script row.")?.parse()?;
        if target > anchor + WINDOW_OPEN && target <= anchor + WINDOW_CLOSE { count += 1; }
    }
    Ok(count)
}

struct SteadySources {
    manifest: Value,
    launcher: Value,
    origin_count: u64,
    origin_gap: u64,
    hz: u64,
}

fn steady_sources(run_dir: &Path) -> Result<SteadySources> {
    // Published only after the run's own checks passed.
    // It is published before the run's final verdict, so that verdict is read first.
    let (launcher, run_result_sha) = crate::run_result::passed_session(run_dir)?;
    ensure!(launcher["collectionScope"] == "windows-live-steady", "Not a steady session.");
    let (result, result_sha) = read_json(&run_dir.join("logs").join("steady-result.json"))?;
    ensure!(crate::strict::text(&launcher["logSha256"], "steady-result.json")?.eq_ignore_ascii_case(&result_sha),
        "The steady result differs from the launcher record.");
    let (plan, plan_sha) = read_json(&run_dir.join("materialized-plan.json"))?;
    ensure!(result["mode"] == "Steady" && result["planSha256"] == plan_sha.as_str(),
        "Not the steady result of this plan.");
    // The closed collection binds PF1 separately from the Host authority journal.
    // Host.sourceSha256 remains the journal digest.
    let (collection, collection_sha) = read_json(&run_dir.join("daybreak-collection.json"))?;
    ensure!(crate::strict::text(&result, "collectionSha256")?.eq_ignore_ascii_case(&collection_sha),
        "The collection differs from the steady result.");
    let anchor = number(&plan, "AnchorTick")?;
    let host = trace(run_dir, "Host", true)?;
    let closed_host = crate::strict::text(&collection["records"]["Host"], "traceSha256")?;
    ensure!(closed_host.eq_ignore_ascii_case(&host.sha256),
        "Host PF1 capture differs from the closed collection.");
    ensure!(number(&result, "sessionId")? == host.session, "Result and capture sessions differ.");
    let open = host.rows.iter().find(|row| row["tick"].as_u64() == anchor.checked_add(WINDOW_OPEN))
        .context("The authority capture lacks the window's opening tick.")?;
    // The declared window is ticks anchor+901..=anchor+4500 and 60 s. Its edges must
    // fall between publications, so it opens half a nominal tick after tick 900: a
    // fixed offset that reads no later row. `firstTick` makes the grader refuse any
    // other set of ticks, so the offset cannot select a kinder one.
    let start = number(open, "elapsedNs")?
        .checked_add(HALF_TICK_NS)
        .context("The Steady window start overflows.")?;

    let mut clients = Vec::new();
    for (stem, key) in [("A", "A:1"), ("B", "B:1")] {
        let client = trace(run_dir, stem, false)?;
        ensure!(client.run == host.run && client.session == host.session && client.hz == host.hz,
            "{stem} is not from the authority's run and counter.");
        let closed = crate::strict::text(&collection["records"][stem], "sourceSha256")?;
        ensure!(closed.eq_ignore_ascii_case(&client.sha256),
            "{stem} capture differs from the closed collection.");
        // The same instant on this client's own recorder clock.
        let shift = (host.origin - client.origin) * 1_000_000_000 / host.hz;
        let client_start = u64::try_from(i128::from(start) + shift)
            .context("The window starts before the client's recorder.")?;
        let frame = client.rows.iter().find(|row| row["elapsedNs"].as_u64() > Some(client_start))
            .context("No client frame in the window.")?;
        clients.push(json!({"path":client.path, "process":client.process, "startNs":client_start,
            "traceSha256":client.sha256,
            "epoch":number(frame, "epoch")?, "inputSamples":window_inputs(&plan, key, anchor)?,
            // Read from the run: the reviewer compares it with the declared profile.
            "qualityProfile":number(&frame["qualityProfile"], "value")?}));
    }

    let manifest = json!({
        "schemaVersion":1, "scope":"windows-live", "clientProfile":"minimum",
        "runId":host.run, "sessionId":host.session,
        "authority":{"path":host.path, "process":host.process, "startNs":start,
            "firstTick":anchor + WINDOW_OPEN + 1, "traceSha256":host.sha256},
        "clients":clients,
        "launcherResult":{"Path":run_dir.join("result.json").to_str().context("Run path is not UTF-8.")?,
            "Sha256":run_result_sha},
        "evidence":{"gatesFrozen":false, "workloadVerified":false, "artifactsMatched":false,
            "functionalRecoveryPassed":false, "timingIsolationVerified":false,
            "presentationVerified":false, "inputToVisibleVerified":false}
    });
    check_manifest(&manifest)?;
    Ok(SteadySources {
        manifest,
        launcher,
        origin_count: host.origin_count,
        origin_gap: host.origin_gap,
        hz: u64::try_from(host.hz).context("Invalid Host counter frequency.")?,
    })
}

pub(crate) fn steady_manifest(run_dir: &Path) -> Result<Value> {
    Ok(steady_sources(run_dir)?.manifest)
}

/// The two original clients admitted by the Steady route.
pub(crate) enum SteadyPresentationClient {
    A,
    B,
}

/// Supply only from independent verification of the original role lifetime and
/// a closed PresentMon 2.6.1 capture: selected native PID for the whole window,
/// shared Windows QPC domain, approved options, clean terminal and accounted
/// ETW loss, and the exact CSV bytes. Supply None if a link is unavailable.
pub(crate) struct VerifiedSteadyPresentation<'a> {
    pub client: SteadyPresentationClient,
    pub native_pid: std::num::NonZeroU32,
    pub launcher_result_sha256: &'a str,
    pub client_trace_sha256: &'a str,
    pub qpc_hz: u64,
    pub csv_sha256: &'a str,
    pub csv: &'a str,
}

/// OS-reported presentation for one original client in the frozen Steady window.
pub(crate) fn steady_presentation(
    run_dir: &Path,
    evidence: Option<VerifiedSteadyPresentation<'_>>,
) -> Result<Value> {
    let steady = steady_sources(run_dir)?;
    steady_presentation_from_sources(&steady, evidence)
}

fn steady_presentation_from_sources(
    steady: &SteadySources,
    evidence: Option<VerifiedSteadyPresentation<'_>>,
) -> Result<Value> {
    let Some(evidence) = evidence else {
        return Ok(json!({
            "scope": "steady-os-presentation",
            "verdict": "Unavailable",
            "reason": "No independently bound, closed PresentMon capture for an original Steady client."
        }));
    };
    let (role, index) = match evidence.client {
        SteadyPresentationClient::A => ("A", 0),
        SteadyPresentationClient::B => ("B", 1),
    };
    let manifest = &steady.manifest;
    ensure!(evidence.launcher_result_sha256.eq_ignore_ascii_case(
        crate::strict::text(&manifest["launcherResult"], "Sha256")?
    ), "PresentMon binding belongs to another launcher result.");
    ensure!(evidence.client_trace_sha256.eq_ignore_ascii_case(
        crate::strict::text(&manifest["clients"][index], "traceSha256")?
    ), "PresentMon binding belongs to another Steady client capture.");

    let attempts = steady.launcher["processes"].as_array()
        .context("The Steady launcher lacks original process records.")?;
    let mut matching = attempts.iter().filter(|row| row["directory"] == role);
    let attempt = matching.next().context("The Steady launcher lacks the selected client.")?;
    let native_pid = evidence.native_pid.get();
    ensure!(matching.next().is_none() && attempt["closed"] == true
        && attempt["cleanup_failed"] == false && attempt["code"].as_i64() == Some(0)
        && attempt["pid"].as_u64() == Some(u64::from(native_pid)),
        "PresentMon PID differs from the unique closed Steady client.");

    ensure!(evidence.qpc_hz == steady.hz
        && steady.origin_count.checked_add(steady.origin_gap).is_some(),
        "Invalid or mismatched Steady QPC bracket.");
    let csv_sha256 = crate::strict::digest(evidence.csv.as_bytes());
    ensure!(evidence.csv_sha256.eq_ignore_ascii_case(&csv_sha256),
        "PresentMon CSV differs from the closed tracer record.");

    let start_ns = number(&manifest["authority"], "startNs")?;
    let mut report = presentation::analyse(
        evidence.csv, native_pid, steady.origin_count, steady.origin_gap, steady.hz, start_ns,
    )?;
    report["scope"] = json!("steady-os-presentation");
    report["role"] = json!(role);
    report["nativePid"] = json!(native_pid);
    report["runId"] = manifest["runId"].clone();
    report["sessionId"] = manifest["sessionId"].clone();
    report["launcherResultSha256"] = manifest["launcherResult"]["Sha256"].clone();
    report["csvSha256"] = json!(csv_sha256);
    Ok(report)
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
