//! Independent offline request, acquired verdict and persisted native journal.
use super::{digest, integer, plan::tick, positive, refusal};
use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};

fn fixture() -> Result<Value> {
    let request = json!({
        "schemaVersion":1, "mode":"Full", "scenarioSha256":"A".repeat(64), "anchorLeadTicks":2700,
        "expected":{"run":"9","session":"9","host":100,"viewer_b":72,"anchor":3000,
            "fences":[4280,4360,4440],"trigger_ticks":[4240,4320,4400]},
        "admission":{"sequence":4,"tick":3750,"player":72,"peer":12,"epoch":2},
        "anchorSource":{"sequence":1,"tick":300}
    });
    let pin = digest(&serde_json::to_vec(&request)?);
    let header = json!({"kind":"authorityCapture","schemaVersion":1,"runId":9,"sessionId":9,"process":100});
    Ok(json!({
        "request":request, "submission":{"pin":pin,"earliest":3751},
        "selection":{"host":100,"scenario":"A".repeat(64)},
        "hosts":[{"identity":100,"stop":"Clean","exit":0,"exitedAt":"synthetic-complete"}],
        "active":[], "header":header, "journalHeader":header,
        "event":{"kind":"fullDisplaySettingsApplication","sequence":6,"tick":3751,"status":"accepted",
            "requestSha256":pin,"scenarioSha256":"A".repeat(64),"admissionSequence":4,"anchorSourceSequence":1,
            "accepted":{"run":"9","session":"9","host":100,"viewer_b":72,"anchor":3000,
                "fences":[4280,4360,4440],"trigger_ticks":[4240,4320,4400]}},
        "row":{"kind":"viewerDisplaySettings","sequence":6,"tick":3751,"result":"accepted",
            "admissionSequence":4,"anchorSourceSequence":1,"sourceSha256":pin.to_ascii_lowercase(),
            "scenarioSha256":"a".repeat(64),"viewer":72,"anchorTick":3000,"bPeer":12,"bEpoch":2,
            "triggerTicks":[4240,4320,4400],"fences":[4280,4360,4440]},
        "scheduled":{"kind":"viewerDisplayScheduled","sequence":9,"player":72,"anchorTick":3000,
            "admissionSequence":4,"stagedAfterTick":4240,"targetTick":4241,"step":"hidePosition"},
        "footer":{"kind":"end","complete":true,"stopComplete":true,"incompleteTicks":0,
            "workerTelemetryDrops":0,"attempted":9,"written":9,"droppedRecords":0}
    }))
}

// Rebuild the expected request from the independent B and committed-base sources.
fn bound_request(scenario: &str, session: i64, host: i64, origin: &Value, admission: &Value) -> Result<Value> {
    ensure!(scenario.len() == 64 && scenario.bytes().all(|b| b.is_ascii_hexdigit() && !b.is_ascii_lowercase()),
        "Full display scenario digest is missing");
    ensure!(session > 0 && host > 0, "Invalid Full display source identity");
    for key in ["player","peer","epoch"] { positive(&admission[key], key)?; }
    let anchor = tick(positive(&origin["tick"], "source tick")?, 2700)?;
    let wakes = [1240, 1320, 1400].map(|n| tick(anchor, n)).into_iter().collect::<Result<Vec<_>>>()?;
    let fences = [1280, 1360, 1440].map(|n| tick(anchor, n)).into_iter().collect::<Result<Vec<_>>>()?;
    ensure!(positive(&admission["tick"], "admission tick")? < tick(anchor, 1214)?
        && positive(&admission["sequence"], "admission sequence")? > positive(&origin["sequence"], "base sequence")?,
        "Full display admission differs from the original source order");
    Ok(json!({
        "schemaVersion":1,"mode":"Full","scenarioSha256":scenario,"anchorLeadTicks":2700,
        "expected":{"run":session.to_string(),"session":session.to_string(),"host":host,"viewer_b":admission["player"],
            "anchor":anchor,"trigger_ticks":wakes,"fences":fences},
        "admission":admission,"anchorSource":origin
    }))
}

fn closure(f: &Value, journal: &[Value]) -> Result<()> {
    let hosts = f["hosts"].as_array().context("Missing Host")?;
    ensure!(f["active"] == json!([]) && hosts.len() == 1 && hosts[0]["identity"] == f["selection"]["host"]
        && hosts[0]["stop"] == "Clean" && hosts[0]["exit"] == 0
        && hosts[0]["exitedAt"].as_str().is_some_and(|t| !t.is_empty()),
        "Full display application requires the original closed Host");
    accounting(&f["footer"], journal)
}

pub(super) fn accounting(footer: &Value, journal: &[Value]) -> Result<()> {
    for field in ["incompleteTicks","workerTelemetryDrops"] {
        ensure!(integer(&footer[field], &format!("Full display authority {field}"))? == 0,
            "Missing complete Full display authority footer");
    }
    ensure!(footer["kind"] == "end" && footer["complete"] == true && footer["stopComplete"] == true
        && footer["attempted"].as_u64() == Some(journal.len() as u64)
        && footer["written"] == footer["attempted"] && footer["droppedRecords"] == 0,
        "Missing complete Full display authority footer");
    for (index, row) in journal.iter().enumerate() {
        let kind = crate::strict::text(row, "kind")?;
        ensure!(!matches!(kind, "authorityCapture" | "end")
            && positive(&row["sequence"], "journal sequence")? == index as i64 + 1,
            "Missing or reordered authority journal row");
    }
    Ok(())
}

fn verdict(app: &Value, journal_header: &Value) -> Result<()> {
    let request = &app["Request"];
    let expected = &request["expected"];
    for header in [&app["AuthorityHeader"], journal_header] {
        ensure!(header["kind"] == "authorityCapture" && header["schemaVersion"] == 1
            && expected["run"] == positive(&header["runId"], "Host run")?.to_string()
            && expected["session"] == positive(&header["sessionId"], "Host session")?.to_string()
            && header["process"] == expected["host"],
            "Full display application event is not from the original Host capture");
    }
    let event = &app["Event"];
    let pin = crate::strict::text(app, "RequestSha256")?;
    ensure!(pin.len() == 64 && pin.bytes().all(|b| b.is_ascii_hexdigit() && !b.is_ascii_lowercase())
        && event["kind"] == "fullDisplaySettingsApplication" && event["requestSha256"] == pin
        && event["scenarioSha256"] == request["scenarioSha256"],
        "Full display application event differs from the original request bytes");
    let sequence = positive(&event["sequence"], "verdict sequence")?;
    let applied = positive(&event["tick"], "verdict tick")?;
    ensure!(sequence > positive(&request["admission"]["sequence"], "admission sequence")?
        && sequence > positive(&request["anchorSource"]["sequence"], "base sequence")?
        && applied >= positive(&request["admission"]["tick"], "admission tick")?
        && applied < positive(&expected["trigger_ticks"][0], "first wake")?
        && event["admissionSequence"] == request["admission"]["sequence"]
        && event["anchorSourceSequence"] == request["anchorSource"]["sequence"],
        "Full display application event is out of the original source order or wake window");
    ensure!(event["status"] == "accepted", "Native Full display settings application was not accepted");
    let actual = &event["accepted"];
    ensure!(actual["run"] == expected["run"] && actual["session"] == expected["session"],
        "Native accepted display settings are missing or foreign");
    for key in ["host","viewer_b","anchor","fences","trigger_ticks"] {
        ensure!(actual[key] == expected[key], "Native accepted display settings differ at {key}");
    }
    Ok(())
}

pub(super) fn native(journal: &[Value]) -> Result<&Value> {
    let mut settings = journal.iter().filter(|row| row["kind"] == "viewerDisplaySettings");
    let row = settings.next().context("Missing native Full settings acceptance")?;
    ensure!(settings.next().is_none(), "Duplicate native Full settings acceptance");
    for key in ["sequence","tick","admissionSequence","anchorSourceSequence","viewer","anchorTick","bPeer","bEpoch"] {
        positive(&row[key], key)?;
    }
    let sha = |s: &Value| s.as_str().is_some_and(|v| v.len() == 64 && v.bytes().all(|b| b.is_ascii_hexdigit()));
    ensure!(row["result"] == "accepted" && row.get("reason").is_none()
        && sha(&row["sourceSha256"]) && sha(&row["scenarioSha256"]),
        "Native Full display settings acceptance is missing, refused or malformed");
    for field in ["triggerTicks","fences"] {
        let values = row[field].as_array().context("Invalid display settings ticks")?;
        ensure!(values.len() == 3, "Invalid native display settings {field}");
        for v in values { positive(v, field)?; }
    }
    Ok(row)
}

// The original request digest is independently pinned by the review owner.
// Re-serializing the parsed request could silently change its byte order.
pub(super) fn evidence(app: &Value, header: &Value, journal: &[Value], row: &Value,
                       source: &Value, b: &Value) -> Result<Value> {
    ensure!(app.as_object().is_some_and(|m| m.len()==5) && app["Request"].is_object()
        && app["Event"].is_object() && app["AuthorityHeader"].is_object(),
        "Missing independently reviewed Full settings application");
    let session = positive(&header["sessionId"], "journal session")?;
    let host = positive(&header["process"], "original Host")?;
    let origin = json!({"sequence":source["sequence"],"tick":source["tick"]});
    let admission = json!({"sequence":b["AdmissionSequence"],"tick":b["AdmissionTick"],
        "player":b["Player"],"peer":b["Peer"],"epoch":b["Epoch"]});
    let request = &app["Request"];
    ensure!(request == &bound_request(crate::strict::text(app,"ScenarioSha256")?, session, host, &origin, &admission)?,
        "Reviewed Full request differs from the original B and anchor sources");
    verdict(app, header)?;
    let event = &app["Event"];
    let actual = &event["accepted"];
    ensure!(["sequence","tick","admissionSequence","anchorSourceSequence"].iter().all(|k| row[*k] == event[*k])
        && event["requestSha256"] == row["sourceSha256"].as_str().context("Missing request digest")?.to_ascii_uppercase()
        && event["scenarioSha256"] == row["scenarioSha256"].as_str().context("Missing scenario digest")?.to_ascii_uppercase()
        && row["viewer"] == actual["viewer_b"] && row["anchorTick"] == actual["anchor"]
        && row["bPeer"] == request["admission"]["peer"] && row["bEpoch"] == request["admission"]["epoch"]
        && row["triggerTicks"] == actual["trigger_ticks"] && row["fences"] == actual["fences"],
        "Native Full display settings differ from the independently reviewed verdict");
    let sequence = positive(&row["sequence"], "native sequence")?;
    ensure!(sequence > positive(&b["BaselinePublication"], "B baseline publication")?
        && positive(&row["tick"], "native tick")? >= positive(&b["BaselineTick"], "B baseline tick")?
        && !journal.iter().take(sequence as usize).any(|r| matches!(r["kind"].as_str(),
            Some("viewerDisplayScheduled" | "viewerDisplay"))),
        "Native Full display settings do not precede scheduling after original B baseline");
    Ok(json!({"Native":row,"Event":event,"Accepted":actual}))
}

fn confirm(f: &Value) -> Result<()> {
    let journal: Vec<_> = (1..=9).map(|index| match index {
        6 => f["row"].clone(),
        9 => f["scheduled"].clone(),
        _ => json!({"kind":"laneCommit","sequence":index}),
    }).collect();
    closure(f, &journal)?;
    let row = native(&journal)?;
    let pin = digest(&serde_json::to_vec(&f["request"])?);
    ensure!(f["submission"]["pin"] == pin && f["selection"]["host"] == f["request"]["expected"]["host"],
        "Original settings fixture changed");
    let app = json!({"Request":f["request"],"RequestSha256":pin,"ScenarioSha256":f["selection"]["scenario"],
        "AuthorityHeader":f["header"],"Event":f["event"]});
    let source = json!({"sequence":1,"tick":300});
    let b = json!({"Player":72,"Peer":12,"Epoch":2,"AdmissionSequence":4,"AdmissionTick":3750,
        "BaselinePublication":5,"BaselineTick":3751});
    evidence(&app, &f["journalHeader"], &journal, row, &source, &b)?;
    ensure!(positive(&f["event"]["tick"], "verdict tick")? >= positive(&f["submission"]["earliest"], "submission tick")?,
        "Application predates the fixture window");
    Ok(())
}

pub(super) fn exercise(id: &str, case: &Value) -> Result<Value> {
    let mut f = fixture()?;
    confirm(&f).context("Valid display settings control was refused")?;
    let pointer = match id {
        "native-result-array" => "/row/result",
        "verdict-status-array" => "/event/status",
        "accepted-run-number" => "/event/accepted/run",
        "accepted-session-array" => "/event/accepted/session",
        "verdict-kind-array" => "/event/kind",
        "verdict-digest-array" => "/event/requestSha256",
        "authority-kind-array" => "/header/kind",
        "incomplete-ticks-text" => "/footer/incompleteTicks",
        "worker-drops-array" => "/footer/workerTelemetryDrops",
        _ => bail!("Unknown display settings case {id}"),
    };
    ensure!(case["pointer"] == pointer, "Wrong display settings mutation");
    let field = f.pointer_mut(pointer).context("Missing settings control field")?;
    let mutation = match id {
        "accepted-run-number" => json!(9),
        "incomplete-ticks-text" => json!("0"),
        _ => json!([&*field]),
    };
    if id == "verdict-digest-array" {
        ensure!(case["wrapOriginal"] == true, "Expected the original request hash as a single-element array");
    } else {
        ensure!(case["replacement"] == mutation, "Unexpected settings replacement");
    }
    *field = mutation;
    let reason = refusal(confirm(&f), case["refusal"].as_str().context("Missing settings diagnostic")?)?;
    Ok(json!({"requestSha256":f["submission"]["pin"],"mutated":pointer,"refusal":reason}))
}
