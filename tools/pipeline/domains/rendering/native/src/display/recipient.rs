//! Join the first registered client sample to the original Host journal.
//! Only a missing append-only B tail is retryable.
use super::{integer, positive};
use anyhow::{Context, Result, bail, ensure};
use regex::Regex;
use serde_json::{Value, json};
use std::{fs::File, io::Read, path::Path};

pub(super) fn lines(path: &Path, limit: usize) -> Result<Vec<String>> {
    let file = File::open(path)?;
    let len = file.metadata()?.len();
    ensure!(len <= 67_108_864, "Oversized Full display observation file");
    let mut bytes = Vec::new();
    file.take(len).read_to_end(&mut bytes)?;
    ensure!(bytes.len() as u64 == len, "Full display observation changed within its snapshot");
    let end = bytes.iter().rposition(|&b| b == b'\n').map_or(0, |i| i + 1);
    ensure!(bytes.len() - end <= 65_536, "Oversized Full display incomplete row");
    let text = std::str::from_utf8(&bytes[..end])?.trim_start_matches('\u{feff}');
    text.lines().take(limit).map(|line| {
        ensure!(line.len() <= 65_536, "Oversized Full display observation");
        Ok(line.to_owned())
    }).collect()
}

#[derive(Clone)]
pub(super) struct Process {
    pub role: &'static str,
    pub identity: i64,
    pub attempt: i64,
    pub epoch: i64,
    pub log: String,
    pub trace: String,
}

pub(super) fn header(h: &Value, process: i64, session: i64, is_host: bool) -> Result<()> {
    let kind = if is_host { "authorityCapture" } else { "capture" };
    ensure!(h["kind"] == kind && h["schemaVersion"] == 1 && session > 0 && h["runId"] == session
        && h["sessionId"] == session && process > 0 && h["process"] == process
        && (is_host || h["role"] == "client"), "Capture identity differs");
    Ok(())
}

fn phase<'a>(client: &Process, phases: &'a [Value]) -> Result<&'a Value> {
    let signal = if client.role == "A" { "a-baseline" } else { "b-first-join" };
    let registered: Vec<_> = phases.iter().filter(|p| p["signal"] == signal).collect();
    ensure!(registered.len() == 1, "Missing or duplicate registered baseline phase");
    let phase = registered[0];
    ensure!(phase["role"] == client.role && phase["attempt"] == 1 && phase["process"] == client.identity
        && phase["log"] == client.log && phase["epoch"] == client.epoch && client.epoch > 0,
        "Registered baseline phase differs");
    Ok(phase)
}

pub(super) fn baseline(root: &Path, client: &Process, phases: &[Value]) -> Result<Value> {
    let phase = phase(client, phases)?;
    let trace = lines(&root.join(&client.trace), 1)?;
    let h = crate::strict::parse(trace.first().context("Missing client header")?)?;
    header(&h, client.identity, 9, false)?;
    let line = usize::try_from(positive(&phase["line"], "phase line")?)?;
    let record = Regex::new(concat!(
        r"\Aclient_observation local_us=[0-9]+ epoch=([1-9][0-9]*) tick=([0-9]+) body_id=([1-9][0-9]*) ",
        r"position_mm=\[(-?[0-9]+), (-?[0-9]+), (-?[0-9]+)\] owner=(?:None|Some\(([0-9]+)\)) ",
        r"revision=([0-9]+) contacts=([0-9]+) baseline=(true|false)\z"
    ))?;
    for (i, text) in lines(&root.join(&client.log), line)?.iter().enumerate() {
        if !text.starts_with("client_observation ") { continue; }
        let captures = record.captures(text).context("Malformed protocol client observation")?;
        let epoch: i64 = captures[1].parse()?;
        let tick: i64 = captures[2].parse()?;
        let body: i64 = captures[3].parse()?;
        let pos = [captures[4].parse::<i32>()?, captures[5].parse::<i32>()?, captures[6].parse::<i32>()?];
        let owner = captures.get(7).map(|m| m.as_str().parse::<i64>()).transpose()?;
        let revision: i64 = captures[8].parse()?;
        let contacts: i64 = captures[9].parse()?;
        ensure!(&captures[10] == "true" && line == i + 1 && epoch == client.epoch
            && tick > 0 && phase["tick"] == tick, "Full original first baseline missing");
        return Ok(json!({"tick":tick,"epoch":epoch,"line":line,
            "state":{"bodyId":body,"positionMm":pos,"owner":owner,"revision":revision,"contacts":contacts}}));
    }
    bail!("Full original first baseline missing")
}

fn state(value: &Value, expected: &Value) -> Result<i64> {
    ensure!(value.get("owner").is_some() && value["owner"] == expected["owner"]
        && value["bodyId"] == expected["bodyId"] && value["positionMm"] == expected["positionMm"]
        && value["contacts"] == expected["contacts"], "D29 baseline body, owner or state differs from the original Full expectation");
    let revision = integer(&value["revision"], "baseline revision")?;
    ensure!(revision >= 0, "Invalid revision");
    Ok(revision)
}

// Read-ObservationClient preserves body and owner as decimal text. Normalize
// only after checking their original types and the registered source line.
pub(super) fn closed(role: &'static str, record: &Value, stream: &Value, session: i64,
                     phases: &[Value]) -> Result<(Process, Value)> {
    let client = Process {
        role, identity:positive(&record["identity"], "recipient process")?,
        attempt:positive(&record["attempt"], "recipient attempt")?,
        epoch:positive(&record["baselineEpoch"], "registered baseline epoch")?,
        log:crate::strict::text(record, "log")?.to_owned(),
        trace:crate::strict::text(record, "trace")?.to_owned(),
    };
    let registered = phase(&client, phases)?;
    header(&stream["Header"], client.identity, session, false)?;
    ensure!(record["role"] == role && client.attempt == 1 && stream["Process"] == client.identity
        && stream["Log"] == client.log && stream["RunId"] == session && stream["SessionId"] == session
        && stream["Complete"] == true && stream["Dropped"] == 0, "Incomplete original {role} capture");
    let sample = &stream["Observations"]["baseline"];
    let line = positive(&sample["line"], "client baseline line")?;
    let tick = positive(&sample["tick"], "client baseline tick")?;
    ensure!(sample["baseline"] == true && sample["epoch"] == client.epoch && sample.get("owner").is_some()
        && registered["tick"] == tick && registered["line"] == line, "Original {role} baseline differs from its phase");
    let decimal = |key: &str| -> Result<i64> {
        let text = crate::strict::text(sample, key)?;
        let value = text.parse::<i64>()?;
        ensure!(value > 0 && text == value.to_string(), "Invalid original client {key}");
        Ok(value)
    };
    let owner = if role == "A" {
        ensure!(sample["owner"].is_null() || sample["owner"] == "", "Unexpected original A owner");
        None
    } else {
        Some(decimal("owner")?)
    };
    let state = json!({"bodyId":decimal("bodyId")?,"owner":owner,"positionMm":sample["positionMm"],
        "contacts":sample["contacts"],"revision":sample["revision"]});
    Ok((client, json!({"epoch":sample["epoch"],"line":line,"tick":tick,"state":state})))
}

// The live reader requires both originals to be active. The closed trace
// must also include later clean departures, after the final display sample.
pub(super) fn check_later(rows: &[Value], bound: &Value, last_sample: i64) -> Result<()> {
    for row in rows {
        if row["epoch"] != bound["Epoch"] { continue; }
        match row["kind"].as_str() {
            Some("retiredPeer") => ensure!(positive(&row["tick"], "original retirement")? > last_sample,
                "D29 original recipient retired before the final display sample"),
            Some("admittedPeer") => ensure!(row["tick"].is_null(), "Repeated D29 timed admission"),
            Some("publishState") => ensure!(row["tick"] != bound["BaselineTick"], "Repeated D29 baseline publication"),
            _ => {}
        }
    }
    Ok(())
}

pub(super) fn bind(rows: &[Value], client: &Process, baseline: &Value, body: i64, anchor: i64,
                   original_a: Option<&Value>) -> Result<Option<Value>> {
    let role = client.role;
    let is_b = role == "B";
    ensure!(is_b == original_a.is_some(), "B needs the original A observation");
    let epoch = positive(&baseline["epoch"], "baseline epoch")?;
    let tick = positive(&baseline["tick"], "baseline tick")?;
    let admissions: Vec<_> = rows.iter().filter(|r| r["kind"] == "admittedPeer"
        && r["epoch"] == epoch && !r["tick"].is_null()).collect();
    let pending = |peer: Option<i64>| -> Result<bool> {
        if !is_b { return Ok(false); }
        for row in rows {
            if row["kind"] == "retiredPeer" && row["epoch"] == epoch { return Ok(false); }
            if row["kind"] != "publishState" { continue; }
            if (row["epoch"] == epoch && positive(&row["tick"], "published tick")? >= tick)
                || (peer.is_some_and(|p| row["peer"] == p) && row["tick"] == tick) {
                return Ok(false);
            }
        }
        Ok(true)
    };
    if admissions.is_empty() && pending(None)? { return Ok(None); }
    ensure!(admissions.len() == 1, "Missing or duplicate viewer display {role} D29 timed admission");
    let admission = admissions[0];
    let admitted = positive(&admission["tick"], "admission tick")?;
    let peer = positive(&admission["peer"], "peer")?;
    let player = positive(&admission["player"], "player")?;
    let published: Vec<_> = rows.iter().filter(|r| r["kind"] == "publishState" && r["tick"] == tick
        && r["epoch"] == epoch && r["peer"] == peer).collect();
    if published.is_empty() && pending(Some(peer))? { return Ok(None); }
    ensure!(published.len() == 1, "Missing or duplicate viewer display {role} D29 baseline publication");
    let publication = published[0];
    let admitted_seq = positive(&admission["sequence"], "admission sequence")?;
    let published_seq = positive(&publication["sequence"], "publication sequence")?;
    let expected = if let Some(a) = original_a {
        ensure!(a["Process"] != client.identity && a["Epoch"] != epoch && a["Peer"] != peer && a["Player"] != player,
            "D29 original A and B identities alias");
        ensure!(positive(&a["BaselinePublication"], "A publication")? < admitted_seq && admitted >= anchor + 184,
            "B admission out of order");
        json!({"bodyId":body,"positionMm":[100,0,0],"owner":a["Player"],"contacts":1})
    } else {
        json!({"bodyId":body,"positionMm":[-100,0,0],"owner":null,"contacts":0})
    };
    let cutoff = if is_b { 784 } else { 20 };
    ensure!(admitted <= tick && tick <= anchor + cutoff && admitted_seq < published_seq,
        "D29 baseline publication or admission chronology differs");
    ensure!(state(&baseline["state"], &expected)? == state(&publication["state"], &expected)?,
        "D29 baseline revisions disagree");
    ensure!(!rows.iter().any(|r| r["kind"] == "retiredPeer" && r["epoch"] == epoch),
        "Full display requires live originals");
    if is_b {
        ensure!(rows.iter().filter(|r| r["kind"] == "publishState" && r["tick"] == tick
            && (r["epoch"] == epoch || r["peer"] == peer)).count() == 1, "Contradictory Full display B baseline publications");
    }
    Ok(Some(json!({"Role":role,"Process":client.identity,"Peer":peer,"Player":player,"Epoch":epoch,
        "AdmissionTick":admitted,"AdmissionSequence":admitted_seq,"BaselineTick":tick,
        "BaselineLine":baseline["line"],"BaselinePublication":published_seq})))
}
