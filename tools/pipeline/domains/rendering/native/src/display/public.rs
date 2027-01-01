//! Closed Full display evidence only. The JSON object joins the named arguments
//! of Open-LiveFullDisplayReview (Launcher, Receipt, Plan, Review) to those of
//! Confirm-LiveFullDisplayTrace (Journal, Records, Recipients, Completions).
//! Opened is reconstructed here, never accepted from the caller.
//!
//! Review has PlanBytes (a JSON array of original octets), PlanSha256,
//! OriginalPlan, Application and, only for a split plan, ControlExercise.
//! Application contains Request, RequestSha256, ScenarioSha256, AuthorityHeader
//! and Event. Journal has Header, Rows, Footer. Records is keyed by original
//! role. Recipients.A/B are the closed New-LiveFullDisplayRecipient objects.
//! Completions is the array of independently validated worker joins.
//! The caller retains the separately reviewed input pins and original logs.
//! This check does not establish movement restoration or whole-run acceptance.

use super::{plan, positive, publish_order, recipient, settings, viewer::snapshot as prior_state};
use crate::strict::text;
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};

fn one<'a>(mut matches: impl Iterator<Item=&'a Value>, what: &str) -> Result<&'a Value> {
    let first = matches.next().with_context(|| format!("Missing {what}"))?;
    ensure!(matches.next().is_none(), "Duplicate {what}");
    Ok(first)
}

fn open(input: &Value) -> Result<Value> {
    let fields = ["Launcher","Receipt","Plan","Review","Journal","Records","Recipients","Completions"];
    ensure!(input.as_object().is_some_and(|m| m.len() == fields.len() && fields.iter().all(|k| m.contains_key(*k))),
        "Expected the original closed Full display arguments");
    let launcher = &input["Launcher"];
    let receipt = &input["Receipt"];
    let review = &input["Review"];
    let run = text(launcher, "runId")?;
    ensure!(run.len() <= 128 && run.as_bytes()[0].is_ascii_alphanumeric()
        && run.bytes().all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.'|b'_'|b'-')),
        "Invalid original launcher run");
    ensure!(launcher["schemaVersion"] == 1 && launcher["scope"] == "windows-live"
        && launcher["subject"] == "experiences/movement/multiplayer" && receipt["subject"] == launcher["subject"]
        && receipt["run"] == run && receipt["evidenceLayer"] == "launcher-collection"
        && receipt["launcher"] == "launcher.json" && receipt["result"] == "pass" && receipt["exitCode"] == 0,
        "Missing matching completed launcher collection");
    let session = positive(&launcher["sessionId"], "session")?;
    let source = positive(&launcher["anchorSourceTick"], "anchor source")?;
    ensure!(launcher["anchorLeadTicks"] == 2700 && launcher["anchorTick"] == plan::tick(source,2700)?,
        "Full display requires the original 2700-tick anchor lead");
    let bytes = review["PlanBytes"].as_array().context("Missing original materialized plan bytes")?
        .iter().map(|v| u8::try_from(v.as_u64().context("Invalid plan octet")?).context("Invalid plan octet"))
        .collect::<Result<Vec<_>>>()?;
    let opened = plan::open(&bytes, &input["Plan"], review, launcher, receipt)?;
    let app = &opened["Application"];
    ensure!(launcher["scenarioSha256"] == app["ScenarioSha256"], "Full display scenario differs");

    let processes = launcher["processes"].as_array().context("Missing original launcher processes")?;
    let records = &input["Records"];
    for role in ["Host","A","B"] {
        let original = one(processes.iter().filter(|r| r["role"] == role), role)?;
        let record = &records[role];
        ensure!(record == original && record["attempt"] == 1 && record["stop"] == "Clean"
            && record["exit"] == 0 && launcher["roleIdentities"][role] == record["identity"],
            "Wrong original {role} process or stop");
        positive(&record["identity"], "process identity")?;
        positive(&record["pid"], "process pid")?;
    }

    if opened["SplitDisplay"] == true {
        let startup = &launcher["d29StartupBinding"];
        ensure!(startup["Case"] == "FullDisplay" && startup["NativeCaseExpected"] == "D29Display"
            && startup["ClaimsOnly"] == true && startup["Run"] == session && startup["Session"] == session
            && startup["HostProcess"] == records["Host"]["identity"]
            && startup["ScenarioSha256"] == app["ScenarioSha256"] && &launcher["fullDisplayApplication"] == app,
            "FullDisplay review differs from original startup or closed application");
    } else {
        ensure!(launcher.get("d29StartupBinding").is_none(), "Legacy Full cannot carry a split exercise");
        if let Some(closed) = launcher.get("fullDisplayApplication") {
            ensure!(closed == app, "Inconsistent closed Full application");
        }
    }
    Ok(opened)
}

fn commit(rows: &[Value], tick: i64, body: i64) -> Result<&Value> {
    let row = one(rows.iter().filter(|r| r["kind"] == "laneCommit" && r["tick"] == tick), "D29 Host checkpoint")?;
    ensure!(row["snapshotStatus"] == "observed" && row["snapshot"]["bodyId"] == body,
        "Missing original D29 body observation at tick {tick}");
    Ok(row)
}

struct Transition {
    step: &'static str,
    signal: &'static str,
    prior: i64,
    wake: i64,
    fence: i64,
    host: (i64,i64),
    b: (i64,i64),
}

const TRANSITIONS: [Transition; 3] = [
    Transition { step:"hidePosition", signal:"position-hidden", prior:1214, wake:1240, fence:1280, host:(-90,2), b:(-90,2) },
    Transition { step:"hideContact", signal:"contact-hidden", prior:1294, wake:1320, fence:1360, host:(-80,2), b:(0,2) },
    Transition { step:"restore", signal:"grants-restored", prior:1376, wake:1400, fence:1440, host:(-60,3), b:(-60,0) },
];

// Source ordinals come exclusively from the original journal. Each decision
// needs the prior Host and both client samples, a committed wake and a later
// same-tick application commit. The viewer checks outbound state and cues.
fn transitions(binding: &Value, schedule: &Value, rows: &[Value], clients: &Value) -> Result<Vec<Value>> {
    let anchor = positive(&binding["AnchorTick"], "anchor")?;
    let body = positive(&binding["BodyId"], "body")?;
    let b = &binding["Roles"]["B"];
    let decisions: Vec<_> = rows.iter().filter(|r| r["kind"] == "viewerDisplayScheduled").collect();
    let outcomes: Vec<_> = rows.iter().filter(|r| r["kind"] == "viewerDisplay").collect();
    ensure!(decisions.len() == 3 && outcomes.len() == 3 && schedule["SchemaVersion"] == 1
        && schedule["Mode"] == "Full" && schedule["Transitions"].as_array().is_some_and(|v| v.len()==3),
        "D29 requires exactly three wakes, decisions and outcomes");
    let mut previous = positive(&b["BaselinePublication"], "original B publication")?;
    let mut previous_lines = [
        positive(&binding["Roles"]["A"]["BaselineLine"], "A baseline line")?,
        positive(&b["BaselineLine"], "B baseline line")?,
    ];
    let mut accepted = Vec::new();
    for (i, spec) in TRANSITIONS.iter().enumerate() {
        let authored = &schedule["Transitions"][i];
        let decision = decisions[i];
        let outcome = outcomes[i];
        let wake = plan::tick(anchor, spec.wake)?;
        let target = plan::tick(wake, 1)?;
        let ordinal = positive(&decision["sequence"], "decision sequence")?;
        ensure!(authored["Step"] == spec.step && authored["WakeOffset"] == spec.wake
            && decision["step"] == spec.step && decision["player"] == b["Player"]
            && decision["admissionSequence"] == b["AdmissionSequence"] && decision["anchorTick"] == anchor
            && decision["stagedAfterTick"] == wake && decision["targetTick"] == target
            && target < plan::tick(anchor, spec.fence)? && ordinal > previous
            && positive(&outcome["sequence"], "applied sequence")? > ordinal,
            "D29 decision differs from scheduled {}", spec.step);

        let prior_tick = plan::tick(anchor, spec.prior)?;
        let prior = commit(rows, prior_tick, body)?;
        let wake_commit = commit(rows, wake, body)?;
        let wake_sequence = positive(&wake_commit["sequence"], "committed wake")?;
        let canonical = &prior["snapshot"];
        ensure!(canonical["owner"] == b["Player"] && positive(&prior["sequence"], "prior checkpoint")? < wake_sequence
            && wake_sequence < ordinal, "D29 prior or wake chronology differs");
        prior_state(canonical, canonical, spec.host.0, spec.host.1, false)?;
        let key = prior_tick.to_string();
        for (role, previous_line) in ["A", "B"].into_iter().zip(&mut previous_lines) {
            let bound = &binding["Roles"][role];
            let published = one(rows.iter().filter(|r| r["kind"] == "publishState" && r["tick"] == prior_tick
                && r["epoch"] == bound["Epoch"] && r["peer"] == bound["Peer"]), "D29 prior publication")?;
            publish_order(published, prior)?;
            let sample = &clients[role]["Observations"]["snapshots"][key.as_str()];
            let line = positive(&sample["line"], "prior confirmation line")?;
            ensure!(sample["tick"] == prior_tick && sample["epoch"] == bound["Epoch"] && line > *previous_line,
                "D29 {role} prior confirmation differs");
            *previous_line = line;
            let (x, hits) = if role=="A" { spec.host } else { spec.b };
            prior_state(&published["state"], canonical, x, hits, false)?;
            prior_state(sample, canonical, x, hits, true)?;
        }
        let applied = commit(rows, target, body)?;
        ensure!(outcome["tick"] == target && outcome["targetTick"] == target && outcome["step"] == spec.step
            && outcome["player"] == b["Player"] && outcome["anchorTick"] == anchor && outcome["outcome"] == "applied",
            "Missing or missed D29 application for {}", spec.step);
        publish_order(outcome, applied)?;
        previous = positive(&outcome["sequence"], "applied sequence")?;
        accepted.push(json!({"Accepted":true,"Signal":spec.signal,"SourceOrdinal":ordinal,"Tick":target,
            "RunId":binding["RunId"],"SessionId":binding["SessionId"],"HostProcess":binding["HostProcess"],
            "Player":b["Player"],"AnchorTick":anchor}));
    }
    Ok(accepted)
}

// The cue worker must have closed cleanly, or be the plan's one qualified
// deliberate interruption. Returns its pid and, for the second, the loss the
// numeric review has to find in the journal.
pub(super) fn cue_worker(launcher: &Value, worker: i64, host: i64, host_pid: i64,
    incarnation: &Value) -> Result<(i64, Value)> {
    let workers = launcher["workers"].as_array().context("Missing original worker records")?;
    let record = one(workers.iter().filter(|r| r["identity"] == worker), "original display worker")?;
    let pid = positive(&record["pid"], "worker pid")?;
    let owned = record["role"] == "Worker" && record["hostPid"] == host_pid && record["log"] == "worker.log"
        && workers.iter().filter(|r| r["pid"] == pid).count() == 1;
    if record["stop"] != "deliberate-interruption" {
        ensure!(owned && record["exit"] == 0, "Expected an independently closed worker for this Host");
        return Ok((pid, Value::Null));
    }
    let observed = &launcher["workerInterruption"];
    let controls = launcher["controls"].as_array().context("Missing original controls")?;
    let applied = one(controls.iter().filter(|c| c["name"] == "worker-interrupted"),
        "worker interruption control")?;
    let exit = record["exit"].as_i64().context("Missing interrupted worker exit")?;
    ensure!(owned && exit != 0 && record["incarnation"] == *incarnation
        && observed["process"] == worker && observed["pid"] == pid
        && observed["incarnation"] == *incarnation && observed["hostProcess"] == host
        && applied["scope"] == "armedOwnedWorkerLoss" && applied["process"] == host
        && applied["workerIncarnation"] == *incarnation,
        "Expected the qualified deliberate interruption of the cue worker");
    let lost = positive(&observed["lostSequence"], "worker loss sequence")?;
    Ok((pid, json!({"pid":pid,"incarnation":incarnation,"exit":exit,"lostSequence":lost})))
}

// Reconcile the public completion selected for the cue with the launcher
// and the exact journal ordinals before forwarding it to the numeric review.
pub(super) fn worker_process(launcher: &Value, host: i64, host_pid: i64, rows: &[Value], cue: &Value)
    -> Result<(i64, Value)> {
    let worker = positive(&cue["workerProcess"], "worker process")?;
    let (pid, interruption) = cue_worker(launcher, worker, host, host_pid,
        &cue["exchange"]["incarnation"])?;
    let exchange = &cue["exchange"];
    let completion = &cue["completion"];
    let values = &cue["workerReplyValues"];
    let verdict = &cue["validatedWorkerReply"];
    let sent = usize::try_from(positive(&exchange["sequence"], "exchange ordinal")? - 1)?;
    let checked = usize::try_from(positive(&verdict["sourceSequence"], "reply ordinal")? - 1)?;
    let native = rows.get(checked).context("Missing original validated worker observation")?;
    let id = positive(&exchange["requestId"], "exchange request")?;
    positive(&completion["sequence"], "original worker completion sequence")?;
    positive(&exchange["requestTick"], "original worker request tick")?;
    for key in ["steps", "hits"] {
        u32::try_from(crate::strict::number(completion, key)?)?;
    }
    ensure!(native["direction"].as_i64().is_some_and(|d| (-1..=1).contains(&d))
        && exchange["kind"] == "worker" && rows.get(sent) == Some(exchange) && exchange["workerPid"] == pid
        && completion["kind"] == "worker_completion" && completion["schemaVersion"] == 1 && completion["pid"] == pid
        && completion["requestId"] == id.to_string() && completion["requestTick"] == exchange["requestTick"]
        && completion["incarnation"] == exchange["incarnation"] && exchange["returnedRequestId"] == id
        && exchange["returnedIncarnation"] == exchange["incarnation"]
        && native["kind"] == "validatedWorkerReply" && native["requestId"] == id
        && native["incarnation"] == exchange["incarnation"] && native["tick"] == exchange["tick"]
        && verdict["process"] == positive(&cue["hostProcess"], "Host process")?.to_string()
        && values["process"] == worker.to_string() && values["sourceSequence"] == completion["sequence"]
        && completion["direction"] == native["direction"] && completion["contactAck"] == 1
        && ["pid","incarnation","requestId","requestTick","direction","steps","hits","contactAck"].iter()
            .all(|key| values[*key] == completion[*key])
        && ["contact","contactAck","direction","requestId","incarnation","tick"].iter()
            .all(|key| verdict[*key] == native[*key]), "Closed display worker source differs");
    Ok((worker, interruption))
}

pub(super) fn review(input: &Value) -> Result<Value> {
    let opened = open(input)?;
    let launcher = &input["Launcher"];
    let journal = &input["Journal"];
    let header = &journal["Header"];
    let records = &input["Records"];
    let clients = &input["Recipients"];
    let host = positive(&records["Host"]["identity"], "original Host")?;
    let session = positive(&launcher["sessionId"], "session")?;
    let anchor = positive(&launcher["anchorTick"], "anchor")?;
    let last_sample = plan::tick(anchor,1469)?;
    let phases = launcher["phases"].as_array().context("Missing registered original phases")?;
    let rows = journal["Rows"].as_array().context("Missing authority records")?;
    recipient::header(header, host, session, true)?;
    settings::accounting(&journal["Footer"], rows)?;
    let native = settings::native(rows)?;
    let index = usize::try_from(positive(&native["sequence"], "settings sequence")? - 1)?;
    // Producer accounting above pins every sequence to its array index.
    let (before, later) = rows.split_at(index);
    let source = one(rows.iter().filter(|r| r["kind"] == "laneCommit" && r["tick"] == launcher["anchorSourceTick"]),
        "original Full base commit")?;
    ensure!(source["snapshotStatus"] == "observed" && positive(&source["sequence"], "source sequence")? <= index as i64,
        "Full display base was unavailable at settings acceptance");
    let body = positive(&source["snapshot"]["bodyId"], "Full body")?;
    let mut roles = json!({});
    for role in ["A","B"] {
        let (process, sample) = recipient::closed(role, &records[role], &clients[role], session, phases)?;
        ensure!(process.identity != host, "Original client aliases Host");
        let bound = recipient::bind(before, &process, &sample, body, anchor, roles.get("A"))?
            .with_context(|| format!("Missing original {role} at settings acceptance"))?;
        recipient::check_later(later, &bound, last_sample)?;
        roles[role] = bound;
    }
    let settings = settings::evidence(&opened["Application"], header, rows, native, source, &roles["B"])?;
    let completions = input["Completions"].as_array().context("Missing validated worker completions")?;
    let cue = one(completions.iter().filter(|c| c["validatedWorkerReply"]["contact"].is_object()
        && c["exchange"]["tick"].as_i64().is_some_and(|t| t > anchor + 1361 && t <= anchor + 1376)),
        "independently validated display worker lineage")?;
    let (worker, interruption) = worker_process(launcher, host,
        positive(&records["Host"]["pid"], "Host PID")?, rows, cue)?;
    let binding = json!({"RunId":session,"SessionId":session,"HostProcess":host,"WorkerProcess":worker,
        "AnchorTick":anchor,"BodyId":body,"Roles":roles});
    let accepted = transitions(&binding, &opened["Schedule"], rows, clients)?;
    let args = json!({"Binding":binding,"Journal":journal,"Accepted":accepted,
        "Recipients":clients,"WorkerJoin":{"completions":[cue],"interruption":interruption}});
    let result = super::viewer::review(&args)?;
    Ok(json!({"PlanSha256":opened["PlanSha256"],"Settings":settings,
        "Numeric":{"Scope":result["Scope"],"AnchorSourceSequence":source["sequence"],
            "Roles":roles,"Accepted":accepted,"Result":result}}))
}
