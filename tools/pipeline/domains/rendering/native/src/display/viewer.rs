//! Terminal viewer observations. The caller owns the independent source,
//! original-role and schedule checks that produced these five inputs.
use super::{integer, positive, publish_order};
use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};
use std::collections::HashMap;

const ROLES: [&str; 2] = ["A", "B"];
const START: i64 = 1214;
const END: i64 = 1469;

fn one<'a>(mut matches: impl Iterator<Item = &'a Value>, label: &str) -> Result<&'a Value> {
    match (matches.next(), matches.next()) {
        (Some(row), None) => Ok(row),
        _ => bail!("Missing or duplicate viewer display {label}"),
    }
}

pub(super) fn snapshot(state: &Value, canonical: &Value, x: i64, hits: i64, client: bool) -> Result<()> {
    let position = state["positionMm"].as_array().filter(|v| v.len() == 3)
        .context("Missing viewer display position")?;
    for (value, expected) in position.iter().zip([x, 0, 0]) {
        ensure!(integer(value, "coordinate")? == expected, "Viewer display payload differs");
    }
    for key in ["bodyId", "owner"] {
        let id = positive(&canonical[key], key)?;
        if client {
            // Read-ObservationClient retains both IDs as original decimal text.
            ensure!(state[key] == id.to_string(), "Invalid or changed original client display {key}");
        } else {
            ensure!(positive(&state[key], key)? == id, "Viewer display changed {key}");
        }
    }
    let revision = integer(&state["revision"], "revision")?;
    ensure!(revision >= 0 && canonical["revision"] == revision
        && integer(&state["contacts"], "contacts")? == hits, "Viewer display payload differs");
    Ok(())
}

struct Transition {
    signal: &'static str,
    step: &'static str,
    deadline: i64,
    sample: i64,
    canonical: (i64, i64),
    viewer_b: (i64, i64),
}

const EXPECTED: [Transition; 3] = [
    Transition {
        signal: "position-hidden", step: "hidePosition", deadline: 1280, sample: 1294,
        canonical: (-80, 2), viewer_b: (0, 2),
    },
    Transition {
        signal: "contact-hidden", step: "hideContact", deadline: 1360, sample: 1376,
        canonical: (-60, 3), viewer_b: (-60, 0),
    },
    Transition {
        signal: "grants-restored", step: "restore", deadline: 1440, sample: END,
        canonical: (100, 3), viewer_b: (100, 3),
    },
];

struct Display<'a> {
    binding: &'a Value,
    recipients: &'a Value,
    anchor: i64,
    // Preserve source order and duplicates within each event type.
    by_kind: HashMap<&'a str, Vec<&'a Value>>,
}

impl<'a> Display<'a> {
    fn rows(&self, kind: &str) -> impl Iterator<Item = &'a Value> + '_ {
        self.by_kind.get(kind).into_iter().flatten().copied()
    }

    fn commit(&self, tick: i64, label: &str) -> Result<&'a Value> {
        one(self.rows("laneCommit").filter(|r| r["tick"] == tick), label)
    }

    fn in_window(&self, value: &Value) -> bool {
        value.as_i64().is_some_and(|tick| (self.anchor + START..=self.anchor + END).contains(&tick))
    }

    fn open(input: &'a Value) -> Result<Self> {
        let binding = &input["Binding"];
        let recipients = &input["Recipients"];
        for key in ["RunId", "SessionId", "HostProcess", "WorkerProcess", "BodyId"] {
            positive(&binding[key], key)?;
        }
        let anchor = positive(&binding["AnchorTick"], "AnchorTick")?;
        ensure!(anchor <= i64::MAX - END, "Viewer display anchor outside tick range");
        let roles = &binding["Roles"];
        let mut processes = [binding["HostProcess"].as_i64(), binding["WorkerProcess"].as_i64(),
            roles["A"]["Process"].as_i64(), roles["B"]["Process"].as_i64()];
        for role in ROLES {
            let bound = &roles[role];
            for key in ["Player", "Peer", "Epoch", "Process"] {
                positive(&bound[key], &format!("{role} {key}"))?;
            }
            let stream = &recipients[role];
            ensure!(stream["RunId"] == binding["RunId"] && stream["SessionId"] == binding["SessionId"]
                && stream["Process"] == bound["Process"] && stream["Complete"] == true
                && stream["Dropped"] == 0 && stream["Observations"]["baseline"]["epoch"] == bound["Epoch"]
                && stream["Observations"]["cues"].is_array(),
                "Viewer display {role} stream is incomplete or mismatched");
        }
        processes.sort_unstable();
        ensure!(processes.windows(2).all(|p| p[0] != p[1])
            && ["Player", "Peer", "Epoch"].iter().all(|&key| roles["A"][key] != roles["B"][key]),
            "Viewer display roles alias");

        let journal = &input["Journal"];
        let header = &journal["Header"];
        let footer = &journal["Footer"];
        let rows = journal["Rows"].as_array().context("Missing viewer display journal rows")?;
        let stop = rows.last().context("Empty viewer display journal")?;
        ensure!(header["kind"] == "authorityCapture" && header["schemaVersion"] == 1
            && header["runId"] == binding["RunId"] && header["sessionId"] == binding["SessionId"]
            && header["process"] == binding["HostProcess"] && footer["kind"] == "end"
            && footer["complete"] == true && footer["stopComplete"] == true
            && footer["written"] == rows.len() && footer["attempted"] == rows.len()
            && positive(&footer["lastTick"], "journal last tick")? >= anchor + END
            && stop["kind"] == "hostStop" && stop["tick"] == footer["lastTick"] && stop["appExitCode"] == 0,
            "Missing complete original viewer display journal");
        for key in ["droppedRecords", "incompleteTicks", "workerTelemetryDrops"] {
            ensure!(integer(&footer[key], key)? == 0, "Viewer display journal has {key}");
        }
        let mut display = Self { binding, recipients, anchor, by_kind: HashMap::new() };
        for (index, row) in rows.iter().enumerate() {
            ensure!(positive(&row["sequence"], "sequence")? == i64::try_from(index + 1)?,
                "Viewer display journal source order differs");
            let kind = crate::strict::text(row, "kind")?;
            display.by_kind.entry(kind).or_default().push(row);
        }
        ensure!(display.rows("hostStop").count() == 1 && stop["debt"] == 0
            && display.rows("laneCommit").last().is_some_and(|row| row["tick"] == stop["tick"])
            && ["sessionClosed", "endpointStopped", "workerAtAppExit", "workerShutdown"].iter()
                .all(|&key| stop[key] == true), "Incomplete viewer display authority stop");
        for role in ROLES {
            let bound = &roles[role];
            let admission = one(display.rows("admittedPeer").filter(|row| {
                row["peer"] == bound["Peer"] && row["epoch"] == bound["Epoch"]
                    && row["player"] == bound["Player"] && !row["tick"].is_null()
            }), &format!("{role} timed admission"))?;
            ensure!(positive(&admission["tick"], "admission tick")? < anchor + START,
                "Viewer display {role} admission was not before the cutoff");
        }
        Ok(display)
    }

    fn samples(&self, accepted: &Value) -> Result<Vec<Value>> {
        let accepted = accepted.as_array().context("Missing accepted viewer display transitions")?;
        let emitted = self.rows("viewerDisplay").collect::<Vec<_>>();
        ensure!(accepted.len() == EXPECTED.len() && emitted.len() == EXPECTED.len(),
            "Viewer display needs three accepted and three emitted transitions");
        let roles = &self.binding["Roles"];
        let player = &roles["B"]["Player"];
        let mut previous_tick = self.anchor;
        let mut previous_ref = 0;
        let mut previous_lines = [0; 2];
        for (role, line) in ROLES.into_iter().zip(&mut previous_lines) {
            let observations = &self.recipients[role]["Observations"];
            *line = positive(&observations["baseline"]["line"], "client baseline line")?;
            if let Some(prior) = observations["snapshots"].get((self.anchor + START).to_string()) {
                let prior_line = positive(&prior["line"], "initial client confirmation line")?;
                ensure!(prior_line > *line, "Viewer display {role} initial confirmation precedes baseline");
                *line = prior_line;
            }
        }
        let mut samples = Vec::new();
        for ((entry, row), check) in accepted.iter().zip(emitted).zip(EXPECTED) {
            let signal = check.signal;
            let target = positive(&entry["Tick"], "accepted tick")?;
            let source = positive(&entry["SourceOrdinal"], "accepted source ordinal")?;
            ensure!(entry["Accepted"] == true && entry["Signal"] == signal
                && ["RunId", "SessionId", "HostProcess", "AnchorTick"].iter()
                    .all(|&key| entry[key] == self.binding[key])
                && &entry["Player"] == player && source > previous_ref && target > previous_tick
                && target < self.anchor + check.deadline,
                "Invalid, stale or late accepted display transition: {signal}");
            ensure!(&row["player"] == player && row["anchorTick"] == self.anchor
                && row["step"] == check.step && row["targetTick"] == target,
                "Viewer display marker does not bind the accepted {signal}");
            ensure!(row["outcome"] != "missed", "Viewer display transition missed: {signal}");
            ensure!(row["outcome"] == "applied" && row["tick"] == target,
                "Viewer display transition was not applied at the accepted tick: {signal}");
            let sequence = positive(&row["sequence"], "applied sequence")?;
            for outbound in self.rows("publishState").chain(self.rows("publishCue")) {
                if outbound["tick"] == target && ROLES.iter().any(|&r| outbound["peer"] == roles[r]["Peer"]) {
                    ensure!(positive(&outbound["sequence"], "outbound sequence")? >= sequence,
                        "Viewer display outbound observation precedes the applied marker: {signal}");
                }
            }
            let tick = self.anchor + check.sample;
            let commit = self.commit(tick, &format!("{signal} Host sample"))?;
            let canonical = &commit["snapshot"];
            ensure!(commit["snapshotStatus"] == "observed" && canonical["bodyId"] == self.binding["BodyId"]
                && &canonical["owner"] == player, "Missing original canonical viewer display state");
            snapshot(canonical, canonical, check.canonical.0, check.canonical.1, false)?;
            let mut refs = json!({});
            for (role, previous_line) in ROLES.into_iter().zip(&mut previous_lines) {
                let bound = &roles[role];
                let publication = one(self.rows("publishState").filter(|r| {
                    r["peer"] == bound["Peer"] && r["epoch"] == bound["Epoch"] && r["tick"] == tick
                }), &format!("{role} {signal} publication"))?;
                publish_order(publication, commit)?;
                let view = &self.recipients[role]["Observations"]["snapshots"][tick.to_string()];
                let line = positive(&view["line"], "original observation line")?;
                ensure!(positive(&publication["sequence"], "publication sequence")? > sequence
                    && view["tick"] == tick && view["epoch"] == bound["Epoch"] && line > *previous_line,
                    "Viewer display {role} publication or confirmed chronology differs");
                *previous_line = line;
                let (x, hits) = if role == "B" { check.viewer_b } else { check.canonical };
                snapshot(&publication["state"], canonical, x, hits, false)?;
                snapshot(view, canonical, x, hits, true)?;
                refs[role] = json!({"Publication":publication["sequence"], "ClientLine":line});
            }
            samples.push(json!({
                "Signal":signal, "AcceptedSource":source, "AppliedSequence":sequence,
                "Tick":tick, "Commit":commit["sequence"], "Recipients":refs
            }));
            previous_tick = tick;
            previous_ref = source;
        }
        Ok(samples)
    }

    fn physical(&self, worker_join: &Value) -> Result<Value> {
        let body = &self.binding["BodyId"];
        let owner = positive(&self.binding["Roles"]["B"]["Player"], "original B player")?;
        for (offset, before, after) in [(1280, -90, -80), (1360, -80, -70)] {
            let edge = self.commit(self.anchor + offset, &format!("physical pre-entry step {offset}"))?;
            ensure!(edge["snapshotStatus"] == "observed" && &edge["snapshot"]["bodyId"] == body
                && edge["snapshot"]["owner"] == owner
                && edge["snapshot"]["contacts"] == 2 && edge["beforeXMm"] == before
                && edge["afterXMm"] == after && edge["began"] == false && edge["ended"] == false
                && edge["overlapping"] == false, "Viewer display physical pre-entry step differs");
        }
        let begin_tick = self.anchor + 1361;
        let exit_tick = self.anchor + 1454;
        let begin = self.commit(begin_tick, "physical begin")?;
        let exit = self.commit(exit_tick, "physical exit")?;
        ensure!(begin["snapshotStatus"] == "observed" && exit["snapshotStatus"] == "observed"
            && begin["began"] == true && begin["ended"] == false && begin["overlapping"] == true
            && begin["beforeXMm"] == -70 && begin["afterXMm"] == -60 && begin["snapshot"]["contacts"] == 3
            && exit["ended"] == true && exit["began"] == false && exit["overlapping"] == false
            && exit["beforeXMm"] == 80 && exit["afterXMm"] == 90 && exit["snapshot"]["contacts"] == 3
            && &begin["snapshot"]["bodyId"] == body && &exit["snapshot"]["bodyId"] == body
            && begin["snapshot"]["owner"] == owner && exit["snapshot"]["owner"] == owner,
            "Viewer display physical begin or exit differs");
        for edge in self.rows("laneCommit").filter(|r| self.in_window(&r["tick"])) {
            for (flag, expected) in [("began", begin_tick), ("ended", exit_tick)] {
                if let Some(value) = edge.get(flag) {
                    ensure!(value.as_bool().is_some_and(|set| !set || edge["tick"] == expected),
                        "Extra physical edge in the viewer display window");
                }
            }
        }
        let cue = one(self.rows("committedCue").filter(|r| self.in_window(&r["tick"])),
            "actual committed cue")?;
        let cue_id = positive(&cue["id"], "committed cue ID")?;
        let tick = positive(&cue["tick"], "committed cue tick")?;
        let ack = one(self.rows("validatedWorkerReply").filter(|r| {
            r["tick"] == tick && r["contact"]["cueId"] == cue_id
        }), "validated cue acknowledgment")?;
        let request = positive(&ack["requestId"], "validated request ID")?;
        let incarnation = positive(&ack["incarnation"], "validated worker incarnation")?;
        let matches = |r: &Value| r["requestId"] == request && r["incarnation"] == incarnation && r["tick"] == tick;
        let completions = worker_join["completions"].as_array().context("Missing worker completions")?;
        let linked = one(completions.iter().filter(|r| matches(&r["exchange"])), "independent worker decoded reply")?;
        let exchange = one(self.rows("worker").filter(|r| matches(r)), "original host exchange")?;
        let exchange_sequence = positive(&exchange["sequence"], "exchange sequence")?;
        // Other incarnations may have been interrupted. This reply must come
        // from one ready worker that shut down cleanly, unless the caller
        // supplies the plan's qualified interruption of this one.
        let pid = positive(&exchange["workerPid"], "exchange worker PID")?;
        let same_worker = |row: &&Value| row["incarnation"] == incarnation;
        let ready = one(self.rows("workerReady").filter(same_worker), "cue worker startup")?;
        ensure!(ready["workerPid"] == pid
            && positive(&ready["sequence"], "worker startup sequence")? < exchange_sequence,
            "Viewer display cue worker lifecycle differs");
        let interruption = &worker_join["interruption"];
        let loss = if interruption.is_null() {
            let shutdown = one(self.rows("workerShutdown").filter(same_worker), "cue worker shutdown")?;
            ensure!(shutdown["workerPid"] == pid && shutdown["clean"] == true
                && exchange_sequence < positive(&shutdown["sequence"], "worker shutdown sequence")?
                && !self.rows("workerLost").any(|row| row["incarnation"] == incarnation),
                "Viewer display cue worker lifecycle differs");
            None
        } else {
            let lost = one(self.rows("workerLost").filter(same_worker), "cue worker loss")?;
            let qualified = one(self.rows("workerQualification").filter(same_worker),
                "cue worker qualification")?;
            let exit = &interruption["exit"];
            let lost_code = &lost["failure"]["exitCode"];
            ensure!(exit.as_i64().is_some_and(|code| code != 0)
                && interruption["pid"] == pid && interruption["incarnation"] == incarnation
                && interruption["lostSequence"] == lost["sequence"]
                && lost["workerPid"] == pid && lost["failure"]["kind"] == "exited"
                && (lost_code.is_null() || lost_code == exit)
                && qualified["workerPid"] == pid && qualified["outcome"] == "exited"
                && &qualified["exitCode"] == exit
                && !self.rows("workerShutdown").any(|row| row["incarnation"] == incarnation),
                "Viewer display cue worker interruption differs");
            Some(positive(&lost["sequence"], "worker loss sequence")?)
        };
        let ack_sequence = positive(&ack["sequence"], "ack sequence")?;
        let cue_sequence = positive(&cue["sequence"], "cue sequence")?;
        ensure!(linked["exchange"]["sequence"] == exchange_sequence && exchange_sequence < ack_sequence
            && exchange["outcome"] == "reply" && tick > begin_tick && tick <= self.anchor + 1376
            && positive(&begin["sequence"], "begin sequence")? < ack_sequence && ack_sequence < cue_sequence
            && ack["contactAck"] == true && &ack["contact"]["bodyId"] == body
            && ack["contact"]["beginTick"] == begin_tick
            && linked["hostProcess"] == self.binding["HostProcess"]
            && linked["workerProcess"] == self.binding["WorkerProcess"]
            && linked["disposition"] == "validated" && linked["completion"]["outcome"] == "reply"
            && linked["validatedWorkerReply"]["sourceSequence"] == ack_sequence
            && linked["workerReplyValues"]["contactAck"] == 1,
            "Viewer display cue lacks genuine validated physical lineage");

        // An ID replay outside the time window also invalidates the sample.
        // The client log reader keeps cue IDs as decimal text.
        let decimal = cue_id.to_string();
        let same_cue = |r: &Value| r["id"] == cue_id || r["id"] == decimal;
        let publication = one(self.rows("publishCue").filter(|r| {
            same_cue(r) || self.in_window(&r["tick"])
        }), "cue publication")?;
        let a = &self.binding["Roles"]["A"];
        ensure!(publication["peer"] == a["Peer"] && publication["epoch"] == a["Epoch"]
            && publication["tick"] == tick && publication["id"] == cue_id
            && positive(&publication["sequence"], "cue publication sequence")? > cue_sequence,
            "Viewer display cue publication, suppression or no-replay check failed");
        // Exchange, acknowledgment, cue and publication are in this order, so
        // a loss after the publication is after all four.
        if let Some(loss) = loss {
            ensure!(positive(&publication["sequence"], "cue publication sequence")? < loss,
                "Viewer display cue worker was lost before the cue was published");
        }
        for role in ROLES {
            let cues = self.recipients[role]["Observations"]["cues"].as_array().context("Missing client cues")?;
            // Validate both streams before filtering. An unparseable watermark
            // cannot establish that a delivery was outside the display window.
            for row in cues {
                let id = &row["id"];
                let valid_id = id.as_u64().is_some_and(|n| n > 0) || id.as_str().is_some_and(|s| {
                    s.parse::<u64>().is_ok_and(|n| n > 0 && n.to_string() == s)
                });
                ensure!(valid_id && positive(&row["tick"], "client cue tick")?
                    <= positive(&row["deliveredThrough"], "client cue watermark")?,
                    "Invalid viewer display {role} client cue");
            }
            let mut deliveries = cues.iter().filter(|r| {
                same_cue(r) || self.in_window(&r["deliveredThrough"])
            });
            if role == "A" {
                let delivery = one(deliveries, "A cue delivery")?;
                let through = positive(&delivery["deliveredThrough"], "delivered through")?;
                ensure!(same_cue(delivery) && delivery["tick"] == tick
                    && (tick..=self.anchor + 1376).contains(&through),
                    "Viewer display cue publication, suppression or no-replay check failed");
            } else {
                ensure!(deliveries.next().is_none(),
                    "Viewer display cue publication, suppression or no-replay check failed");
            }
        }
        Ok(json!({
            "Begin":begin["sequence"], "Exit":exit["sequence"], "Ack":ack_sequence,
            "Cue":cue_sequence, "APublication":publication["sequence"]
        }))
    }
}

// The production chain for the cue worker: the launcher decides which loss
// counts, then the journal check places it after the whole cue.
pub(super) fn exercise_cue_worker(case: &Value) -> Result<Value> {
    let run = |case: &Value| -> Result<Value> {
        let completion = &case["join"]["completions"][0];
        let mut by_kind: HashMap<&str, Vec<&Value>> = HashMap::new();
        // The focused fixture omits unrelated journal rows, retaining original ordinals.
        let mut journal = vec![Value::Null; 64];
        for row in case["rows"].as_array().context("Missing case rows")? {
            let ordinal = usize::try_from(positive(&row["sequence"], "fixture sequence")? - 1)?;
            let slot = journal.get_mut(ordinal).context("Fixture sequence is out of range")?;
            ensure!(slot.is_null(), "Duplicate fixture sequence");
            *slot = row.clone();
            by_kind.entry(row["kind"].as_str().context("Missing row kind")?).or_default().push(row);
        }
        let (worker, interruption) = super::public::worker_process(&case["launcher"],
            positive(&case["binding"]["HostProcess"], "Host process")?,
            positive(&case["hostPid"], "Host PID")?, &journal, completion)?;
        ensure!(case["binding"]["WorkerProcess"] == worker, "Fixture cue worker differs");
        let mut join = case["join"].clone();
        join["interruption"] = interruption;
        Display { binding: &case["binding"], recipients: &case["recipients"],
            anchor: positive(&case["anchor"], "anchor")?, by_kind }.physical(&join)
    };
    let physical = run(case)?;
    let mut refusals = Vec::new();
    for variant in case["variants"].as_array().filter(|v| v.len() == 6).context("Expected six variants")? {
        let mut changed = case.clone();
        for edit in variant["edits"].as_array().context("Missing variant edits")? {
            let pointer = edit["pointer"].as_str().context("Missing edit pointer")?;
            *changed.pointer_mut(pointer).with_context(|| format!("Missing {pointer}"))? = edit["value"].clone();
        }
        let expected = variant["refusal"].as_str().filter(|text| !text.is_empty())
            .context("Missing expected refusal")?;
        let error = run(&changed).err().context("Expected a refusal but the evidence was accepted")?.to_string();
        ensure!(error.contains(expected), "Expected {expected}, observed {error}");
        refusals.push(json!({"name":variant["name"],"refusal":error}));
    }
    // The projection route has no launcher record, so it takes no interruption.
    let claimed = json!({"WorkerJoin":{"interruption":{"exit":1}}});
    let error = super::review(&claimed, false).err()
        .context("Expected a refusal but the projection took an interruption")?.to_string();
    ensure!(error.contains("The projection alone cannot establish a worker interruption"),
        "Unexpected projection refusal: {error}");
    refusals.push(json!({"name":"claimed interruption","refusal":error}));
    Ok(json!({"physical":physical,"refusals":refusals}))
}

pub(super) fn review(input: &Value) -> Result<Value> {
    let display = Display::open(input)?;
    let samples = display.samples(&input["Accepted"])?;
    let physical = display.physical(&input["WorkerJoin"])?;
    Ok(json!({"Scope":"full-viewer-display-only", "Samples":samples, "Physical":physical}))
}
