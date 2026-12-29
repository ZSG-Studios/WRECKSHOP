//! Match each control image to the closed client recorder and original stdout.
//! Writer failures on rejected candidates remain visible in the attempt history.
use super::*;
use super::scene::{body, digits as parse_digits, one};
use regex::Regex;
use std::collections::{BTreeSet, HashMap};
use std::sync::LazyLock;

const STALL: &str = "control-stall";
const REQUEST: &str = "client_frame_readback_request";
const READBACK: &str = "client_frame_readback";
const ERROR: &str = "client_frame_readback_error";
const EXTRACT: &str = "client_render_extraction";
const CANDIDATE: &str = "client_frame_control_candidate";
const SEARCH: &str = "client_frame_control_search";
const HOLD: &str = "client_frame_control_hold";
const INSPECT: &str = "needs-human-inspection";

static STATE: LazyLock<Regex> = LazyLock::new(|| Regex::new(concat!(
    r"^Some\(ConfirmedState \{ tick: ([0-9]+), body_id: ([1-9][0-9]*), ",
    r"position_mm: (\[-?[0-9]+, -?[0-9]+, -?[0-9]+\]), owner: (None|Some\([0-9]+\)), ",
    r"revision: ([0-9]+), contacts: ([0-9]+) \}\)$"
)).expect("fixed ConfirmedState format"));

static NUMBERED: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^control-0[1-4]-(first|second)$").expect("fixed candidate format")
});

fn rows<'a>(log: &'a [V], producer: &'static str) -> impl Iterator<Item = &'a V> {
    log.iter().filter(move |row| row["producer"] == producer)
}

fn digits(row: &V, key: &str) -> Result<u64> {
    parse_digits(text(row, key)?).with_context(|| format!("Malformed control field {key}"))
}

fn successor(value: u64) -> Result<u64> {
    value.checked_add(1).context("Control frame identity overflow")
}

fn image_marker(value: &str) -> Result<Option<&str>> {
    if value == "None" { return Ok(None); }
    let kind = value.strip_prefix("Some(\"").and_then(|v| v.strip_suffix("\")"))
        .context("Unrecognized frame control image marker")?;
    ensure!(matches!(kind, STALL | "control-first" | "control-second") || NUMBERED.is_match(kind),
        "Unrecognized frame control image marker");
    Ok(Some(kind))
}

struct Pf1 {
    frames: HashMap<u64, V>,
    links: HashMap<u64, Vec<V>>,
    confirmed: HashMap<(u64, u64), Vec<(u64, u64)>>,
}

impl Pf1 {
    fn read(snapshot: &Snapshot) -> Result<Self> {
        let wire = std::fs::read_to_string(&snapshot.trace)?;
        if let Some(pin) = snapshot.report.get("captureSha256") {
            ensure!(*pin == strict::digest(wire.as_bytes()), "Original frame control PF1 capture changed");
        }
        let capture = crate::timing::capture::read(&wire, &snapshot.header, &snapshot.header, false)?;
        ensure!(capture.finished && capture.dropped == 0 && capture.gaps.is_empty(),
            "Frame control requires a complete, lossless PF1 capture");
        let mut result = Self {
            frames: HashMap::new(), links: HashMap::new(), confirmed: HashMap::new(),
        };
        // With no gaps, sequence equals the zero-based line index after the header.
        // The common decoder already parsed and retained every frame.
        let mut frames = capture.rows.into_iter().peekable();
        for (offset, line) in wire.lines().enumerate().skip(1) {
            if frames.peek().is_some_and(|frame| frame["sequence"].as_u64() == Some(offset as u64)) {
                let frame = frames.next().context("Missing PF1 frame")?;
                let id = n(&frame, "frame")?;
                ensure!(result.frames.insert(id, frame).is_none(), "Duplicate PF1 frame {id}");
                continue;
            }
            let link = strict::parse(line)?;
            if link["kind"] != "link" || link["phase"] != "clientConfirmed" { continue; }
            let frame = n(&link, "frame")?;
            let identity = (n(&link, "epoch")?, n(&link, "tick")?);
            result.confirmed.entry(identity).or_default().push((frame, n(&link, "sequence")?));
            result.links.entry(frame).or_default().push(link);
        }
        ensure!(frames.next().is_none(), "Unmatched PF1 frame sequence");
        Ok(result)
    }

    fn joined(&self, id: u64, epoch: u64, tick: u64, applied: u64) -> Result<&V> {
        let frame = self.frames.get(&id).with_context(|| format!("Missing PF1 frame {id}"))?;
        ensure!(n(frame, "epoch")? == epoch && n(frame, "confirmedTick")? == tick,
            "Matching PF1 epoch/tick frame missing at PF1 frame {id}");
        let sequence = n(frame, "sequence")?;
        let links = self.links.get(&id).map(Vec::as_slice).unwrap_or_default();
        ensure!(links.len() as u64 == applied, "PF1 confirmed link count differs at frame {id}");
        for link in links {
            ensure!(n(link, "epoch")? == epoch && n(link, "sequence")? < sequence
                && n(link, "tick")? <= tick, "PF1 confirmed links disagree at frame {id}");
        }
        let confirmations = self.confirmed.get(&(epoch, tick)).context("Missing PF1 applied confirmation")?;
        let [(applied_frame, applied_sequence)] = confirmations.as_slice() else {
            bail!("Expected one PF1 applied confirmation");
        };
        ensure!(*applied_frame <= id && *applied_sequence < sequence,
            "PF1 applied confirmation does not precede its frame record");
        Ok(frame)
    }

    fn uninterrupted(&self, start: u64, end: u64, epoch: u64) -> Result<()> {
        ensure!(epoch > 0 && end.checked_sub(start).is_some_and(|span| span < self.frames.len() as u64),
            "Original Movement frame interval unavailable");
        let mut previous = None;
        for id in start..=end {
            let frame = self.frames.get(&id).context("Missing original Movement PF1 frame")?;
            let tick = n(frame, "confirmedTick")?;
            ensure!(n(frame, "epoch")? == epoch && previous.is_none_or(|prior| prior <= tick),
                "Original Movement epoch or confirmation continuity differs at PF1 frame {id}");
            previous = Some(tick);
        }
        Ok(())
    }
}

struct Evidence<'a> {
    log: &'a [V],
    directory: &'a Path,
    numbered: bool,
    pf1: Pf1,
    images: HashMap<String, V>,
}

// The producer chooses extraction_cutoff from the same extraction count
// it publishes as the terminal marker. Four pairs do not waive that guard.
pub(super) fn exhausted(count:usize, ordinal:u64, cutoff:bool)->bool{
    (count==4 || ordinal>=360) && (!cutoff || ordinal>=360)
}

impl Evidence<'_> {
    fn sample(&self, bevy: u64) -> Result<V> {
        let key = bevy.to_string();
        let sample = one(self.log, "client_frame_control_sample", |r| r["bevy_frame"] == key)?;
        let scene = one(self.log, EXTRACT, |r| r["bevy_frame"] == key)?;
        let pf1 = digits(sample, "pf1_frame")?;
        let ordinal = digits(sample, "extraction")?;
        let applied = digits(sample, "applied_samples")?;
        ensure!(pf1 > 0 && ordinal > 0, "Invalid control sample identity");
        if self.numbered || scene.get("pf1_frame").is_some() || scene.get("pf1_status").is_some() {
            queued(scene, pf1)?;
        }

        let confirmed = text(sample, "confirmed")?;
        let state = STATE.captures(confirmed).context("Missing or malformed confirmed control state")?;
        let epoch = option(text(sample, "epoch")?)?.context("Missing control epoch")?;
        let cue = option(text(sample, "cue_id")?)?;
        let tick = option(text(scene, "confirmed_tick")?)?.context("Missing extracted tick")?;
        ensure!(scene["screen"] == "Movement" && scene["epoch"] == sample["epoch"]
            && tick == state[1].parse::<u64>()? && scene["owner"] == &state[4]
            && scene["cue_id"] == sample["cue_id"] && scene["visible_floor"] == "true"
            && n(scene, "line")? < n(sample, "line")?,
            "Control sample and Movement extraction disagree at Bevy frame {bevy}");
        body(scene)?;
        let epoch_key = epoch.to_string();
        let tick_key = tick.to_string();
        let observation = one(self.log, "client_observation", |row| {
            row["epoch"] == epoch_key && row["tick"] == tick_key
        })?;
        ensure!(n(observation, "line")? < n(scene, "line")?
            && observation["body_id"] == &state[2] && observation["position_mm"] == &state[3]
            && observation["owner"] == &state[4] && observation["revision"] == &state[5]
            && observation["contacts"] == &state[6],
            "Confirmed sample and client observation disagree at Bevy frame {bevy}");
        let cue_line = if let Some(id) = cue {
            let cue_key = id.to_string();
            let delivery = one(self.log, "client_cue", |r| r["epoch"] == epoch_key && r["id"] == cue_key)?;
            let line = n(delivery, "line")?;
            ensure!(digits(delivery, "tick")? <= tick && line < n(scene, "line")?,
                "Control cue delivery does not precede its extraction");
            Some(line)
        } else { None };
        let frame = self.pf1.joined(pf1, epoch, tick, applied)?;
        Ok(json!({
            "bevyFrame":bevy, "pf1Frame":pf1, "pf1Sequence":frame["sequence"],
            "extractionOrdinal":ordinal, "image":image_marker(text(sample, "image")?)?,
            "fixedVisits":digits(sample, "fixed_visits")?, "appliedSamples":applied,
            "appliedCues":digits(sample, "applied_cues")?, "epoch":epoch, "confirmed":confirmed,
            "cue":cue, "tick":tick, "extent":frame["renderExtent"]["value"],
            "outputExtent":frame["outputExtent"]["value"],
            "stdoutLines":{"sample":sample["line"], "extraction":scene["line"],
                "observation":observation["line"], "cue":cue_line}
        }))
    }

    fn image(&self, kind: &str) -> Result<V> {
        let request = one(self.log, REQUEST, |r| r["kind"] == kind)?;
        let frame = digits(request, "bevy_frame")?;
        ensure!(frame > 0 && request["bevy_frame"] == frame.to_string()
            && request["attempt"] == "1" && request["screen"] == "Movement",
            "Invalid readback request for {kind}");
        let mut sample = self.sample(frame)?;
        ensure!(sample["image"] == kind && n(request, "line")? < n(&sample["stdoutLines"], "extraction")?,
            "Readback request and extracted sample disagree for {kind}");
        sample["stdoutLines"]["request"] = request["line"].clone();
        let entry = self.images.get(kind).with_context(|| format!("Missing {kind} report"))?;
        if self.numbered && rows(self.log, ERROR).any(|r| r["kind"] == kind) {
            let error = one(self.log, ERROR, |r| r["kind"] == kind)?;
            let stderr = error["stderr"].as_bool().context("Missing writer stream")?;
            let expected = self.directory.join(format!("{kind}.png"));
            let logged: String = serde_json::from_str(text(error, "path")?)?;
            ensure!(!rows(self.log, READBACK).any(|r| r["kind"] == kind)
                && error["bevy_frame"] == request["bevy_frame"] && error["attempt"] == "1/1"
                && (stderr || n(error, "line")? > n(&sample["stdoutLines"], "sample")?)
                && scene::path_matches(&logged, &expected)?,
                "Missing or contradictory terminal failure for {kind}");
            sample["failure"] = json!({"stream":if stderr { "stderr" } else { "stdout" },
                "line":n(error, "line")?, "reason":text(error, "error")?});
            sample["outcome"] = json!("failed");
            sample["unverifiedFilePresent"] = json!(expected.try_exists()?);
            return Ok(sample);
        }
        ensure!(entry["status"] == INSPECT, "{kind} unavailable: {}", entry["reason"]);
        let readback = one(self.log, READBACK, |r| r["kind"] == kind)?;
        ensure!(!self.numbered || readback["attempt"] == "1", "Missing or invalid write attempt on {kind} readback");
        let extent = json!([n(&entry["pixels"], "width")?, n(&entry["pixels"], "height")?]);
        let line = n(&entry["stdoutLines"], "readback")?;
        ensure!(entry["bevyFrame"] == sample["bevyFrame"] && n(&sample["stdoutLines"], "sample")? < line
            && sample["extent"] == extent && sample["outputExtent"] == extent,
            "Image marker, order, or PF1 extent disagrees for {kind}");
        sample["stdoutLines"]["readback"] = json!(line);
        if self.numbered { sample["outcome"] = json!("readback"); }
        Ok(sample)
    }

    fn candidates(&self, stall: &V, progress: &mut V) -> Result<Option<V>> {
        let mut expected = BTreeSet::from([STALL.to_owned()]);
        let mut transitions: Vec<_> = rows(self.log, CANDIDATE).collect();
        transitions.sort_by(|a, b| a["pair"].as_str().cmp(&b["pair"].as_str()));
        let mut selected = None;
        let mut cutoff = false;
        let mut prior_frame = n(stall, "bevyFrame")?;
        let mut prior_pf1 = n(stall, "pf1Frame")?;
        let mut prior_ordinal = n(stall, "extractionOrdinal")?;
        let mut prior_line = n(&stall["stdoutLines"], "request")?;
        let count = transitions.len();
        for (index, transition) in transitions.into_iter().enumerate() {
            let id = format!("{:02}", index + 1);
            ensure!(index < 4 && transition["pair"] == id && selected.is_none(),
                "Frame control candidates exceed the cap, skip an ID, or continue after selection");
            let first_kind = format!("control-{id}-first");
            let first = self.image(&first_kind).with_context(|| first_kind.clone())?;
            expected.insert(first_kind);
            let bevy = n(&first, "bevyFrame")?;
            let pf1 = n(&first, "pf1Frame")?;
            let ordinal = n(&first, "extractionOrdinal")?;
            let request_line = n(&first["stdoutLines"], "request")?;
            let line = n(transition, "line")?;
            let next = successor(bevy)?;
            ensure!(transition["first_frame"] == bevy.to_string() && transition["next_frame"] == next.to_string()
                && bevy > prior_frame && pf1 > prior_pf1 && ordinal > prior_ordinal && ordinal <= 360
                && request_line > prior_line && line > request_line && first["epoch"] == stall["epoch"],
                "Candidate {id} frame identity or order disagrees");

            // Keep the original first image even if validating the transition or second image fails.
            let attempts = progress["attempts"].as_array_mut().context("Missing candidate history")?;
            attempts.push(json!({
                "pair":id, "transition":transition["status"], "reason":transition["reason"],
                "line":line, "nextBevyFrame":next, "first":first
            }));
            prior_frame = next;
            prior_pf1 = pf1;
            prior_ordinal = ordinal;
            prior_line = line;
            match text(transition, "status")? {
                "rejected" => {
                    cutoff = transition["reason"] == "extraction_cutoff";
                    ensure!(transition["reason"] == "next_frame_ineligible"
                        || (transition["reason"] == "extraction_cutoff" && index + 1 == count),
                        "Unexpected rejection reason or continuation after cutoff for candidate {id}");
                }
                "selected" => {
                    ensure!(transition["reason"] == "unchanged", "Unexpected selection reason for candidate {id}");
                    let second_kind = format!("control-{id}-second");
                    let second = self.image(&second_kind).with_context(|| second_kind.clone())?;
                    expected.insert(second_kind);
                    ensure!(n(&second, "bevyFrame")? == next && n(&second["stdoutLines"], "request")? > line,
                        "Candidate {id} second request does not match the selected update");
                    attempts[index]["second"] = second.clone();
                    selected = Some(json!({"id":id,"first":first,"second":second}));
                }
                _ => bail!("Unknown terminal transition for candidate {id}"),
            }
        }
        for producer in [REQUEST, READBACK, ERROR] {
            for row in rows(self.log, producer) {
                let kind = text(row, "kind")?;
                ensure!(!kind.to_ascii_lowercase().starts_with("control-") || expected.contains(kind),
                    "Unaccounted control image activity for {kind}");
            }
        }
        let search = one(self.log, SEARCH, |_| true)?;
        let ordinal = digits(search, "extraction")?;
        let terminal_line = n(search, "line")?;
        ensure!(search["pairs_started"] == count.to_string() && ordinal >= n(stall, "extractionOrdinal")?
            && terminal_line > prior_line, "Candidate search terminal and its observed attempts disagree");
        progress["search"] = json!({"status":search["status"],"pairsStarted":count,
            "extractionOrdinal":ordinal,"stdoutLine":search["line"]});
        let consistent = if let Some(pair) = &selected {
            // Last chains request then finish_update before extraction. Writer
            // completion can arrive later or on stderr and has no bearing here.
            let lines = &pair["second"]["stdoutLines"];
            search["status"] == "selected" && ordinal < n(&pair["second"], "extractionOrdinal")?
                && n(lines, "request")? < terminal_line && terminal_line < n(lines, "extraction")?
        } else {
            search["status"] == "exhausted" && exhausted(count, ordinal, cutoff)
        };
        ensure!(consistent, "Candidate search terminal does not match selection or exhaustion");
        Ok(selected)
    }

    fn hold(&self, stall: &V, progress: &mut V) -> Result<()> {
        let bevy = n(stall, "bevyFrame")?;
        let pf1 = n(stall, "pf1Frame")?;
        let extraction = n(&stall["stdoutLines"], "extraction")?;
        let mut earlier = HashMap::new();
        for scene in rows(self.log, EXTRACT) {
            if let Ok(id) = digits(scene, "bevy_frame") {
                if id < bevy {
                    earlier.entry(id).and_modify(|slot| *slot = None).or_insert(Some(scene));
                }
            }
        }
        let epoch = n(stall, "epoch")?;
        let mut warm = BTreeSet::new();
        for scene in earlier.values().flatten() {
            if scene["screen"] != "Movement" || scene["pf1_status"] != "queued"
                || n(scene, "line")? >= extraction || option(text(scene, "epoch")?)? != Some(epoch) {
                continue;
            }
            let (Some(id), Some(tick)) = (option(text(scene, "pf1_frame")?)?, option(text(scene, "confirmed_tick")?)?) else {
                continue;
            };
            if id < pf1 && self.pf1.frames.get(&id).is_some_and(|frame| {
                frame["epoch"].as_u64() == Some(epoch) && frame["confirmedTick"].as_u64() == Some(tick)
            }) {
                warm.insert(id);
            }
        }
        ensure!(n(stall, "extractionOrdinal")? > 120 && warm.len() >= 120,
            "Hold did not follow the required Movement warmup");
        let first = *warm.iter().rev().nth(119).context("Missing original Movement warmup")?;
        self.pf1.uninterrupted(first, pf1, epoch)?;

        let begin = one(self.log, HOLD, |r| r["phase"] == "begin")?;
        let end = one(self.log, HOLD, |r| r["phase"] == "end")?;
        for mark in [begin, end] {
            ensure!(mark["bevy_frame"] == bevy.to_string() && mark["pf1_frame"] == pf1.to_string()
                && mark["epoch"] == format!("Some({})", n(stall, "epoch")?)
                && mark["tick"] == format!("Some({})", n(stall, "tick")?),
                "Hold marker identity disagrees with stall sample");
        }
        let start = digits(begin, "local_ns")?;
        let stop = digits(end, "local_ns")?;
        let measured = digits(end, "measured_ns")?;
        ensure!(begin["requested_ms"] == "100" && measured >= 100_000_000
            && stop.checked_sub(start).is_some_and(|elapsed| elapsed >= measured)
            && n(begin, "line")? > n(&stall["stdoutLines"], "sample")?
            && n(end, "line")? > n(begin, "line")?
            && n(end, "line")? < n(&stall["stdoutLines"], "readback")?,
            "Missing or insufficient measured 100 ms pre-render hold");

        let before = self.sample(bevy.checked_sub(1).context("Missing prior hold frame")?)?;
        let after = self.sample(successor(bevy)?)?;
        consecutive(&before, stall)?;
        consecutive(stall, &after)?;
        ensure!(n(&after["stdoutLines"], "sample")? > n(end, "line")?,
            "Next render sample did not follow the hold end");
        progress["hold"] = json!({
            "requestedMs":100,"measuredNs":measured,"beginLine":begin["line"],"endLine":end["line"],
            "beginLocalNs":start,"endLocalNs":stop,"before":before,"stall":stall,"after":after
        });
        if self.numbered {
            let completions: Vec<_> = rows(self.log, "client_frame_control_stall_render_complete").collect();
            let first = progress["attempts"].as_array().and_then(|a| a.first()).map(|a| &a["first"]);
            let line = release(stall, end, &completions, first)?;
            progress["hold"]["renderCompleteLine"] = json!(line);
        }
        Ok(())
    }

    fn acquired_surface(&self, sample: &V) -> Result<V> {
        let bevy = n(sample, "bevyFrame")?.to_string();
        let pf1 = n(sample, "pf1Frame")?.to_string();
        let key = |row: &V| row["bevy_frame"] == bevy;
        let surface = one(self.log, "client_frame_control_surface", key)?;
        let join = one(self.log, "client_frame_control_surface_join", key)?;
        let cadence = one(self.log, "client_frame_control_cadence", key)?;
        ensure!(surface["stderr"] == false && join["stderr"] == true
            && [surface, join, cadence].iter().all(|row| row["pf1_frame"] == pf1)
            && cadence["focused"] == "true" && cadence["policy"] == "continuous"
            && n(cadence, "line")? < n(surface, "line")?
            && n(surface, "line")? < n(&sample["stdoutLines"], "sample")?
            && [surface, join].iter().all(|row| row["acquired"] == "true"
                && row["requested"] == "AutoNoVsync" && row["width"] == "1280" && row["height"] == "720")
            && sample["outputExtent"] == json!([1280, 720]),
            "Original primary acquisition, cadence, or native extent disagrees at Bevy frame {bevy}");
        let join_line = n(join, "line")?;
        let config = rows(self.log, "surface-configuration")
            .filter(|row| row["line"].as_u64().is_some_and(|line| line < join_line))
            .last().context("No original concrete surface configuration before acquisition")?;
        ensure!(config["width"] == "1280" && config["height"] == "720",
            "Original primary acquisition and configured extent disagree");
        let requested = one(self.log, "client_frame_control_swapchain", |_| true)?;
        let native = one(self.log, "native-swapchain", |_| true)?;
        let adapter = one(self.log, "selected-adapter", |_| true)?;
        ensure!(requested["configured"] == "Native" && requested["source"] == "diagnostic"
            && adapter["backend"] == "Vulkan" && n(native, "line")? < n(adapter, "line")?
            && n(adapter, "line")? < n(config, "line")?
            && rows(self.log, "dxgi-swapchain").next().is_none()
            && config["mode"] == "Immediate",
            "Original frame control did not acquire the required native Immediate surface");
        Ok(json!({"stdoutLine":surface["line"],"stderrLine":join_line,
            "configurationLine":config["line"],"configuredMode":config["mode"]}))
    }

    fn check(&self, progress: &mut V, movement_ready: bool, portable: bool) -> Result<()> {
        let stall = self.image(STALL).context(STALL)?;
        let selected = if self.numbered {
            let selected = self.candidates(&stall, progress);
            ensure!(stall["outcome"] == "readback", "Held frame has an explicit readback failure");
            selected
        } else {
            Ok(Some(json!({"first":self.image("control-first")?, "second":self.image("control-second")?})))
        };
        self.hold(&stall, progress)?;
        if portable {
            progress["hold"]["surface"] = self.acquired_surface(&stall)?;
        }
        let Some(mut pair) = selected? else {
            if progress["attempts"].as_array().is_some_and(|attempts| attempts.len() == 4) {
                progress["criteria"] = json!("not-met");
                bail!("Frame control exhausted four candidates without a selected pair");
            }
            bail!("No frame control candidate selected within the extraction window");
        };
        let first = &pair["first"];
        let second = &pair["second"];
        if self.numbered && (first["outcome"] != "readback" || second["outcome"] != "readback") {
            progress["criteria"] = json!("not-met");
            bail!("Selected pair has an explicit readback failure");
        }
        let first_frame = n(first, "bevyFrame")?;
        ensure!(n(&stall, "bevyFrame")? < first_frame && n(&stall, "pf1Frame")? < n(first, "pf1Frame")?
            && stall["epoch"] == first["epoch"] && n(second, "extractionOrdinal")? <= 360,
            "Adjacent pair occurs outside the required Movement order or extraction window");
        let baseline = self.sample(first_frame.checked_sub(1).context("Missing baseline frame")?)?;
        self.pf1.uninterrupted(n(&stall, "pf1Frame")?, n(second, "pf1Frame")?, n(&stall, "epoch")?)?;
        consecutive(&baseline, first)?;
        consecutive(first, second)?;
        for sample in [first, second] {
            if n(sample, "fixedVisits")? != 0 || n(sample, "appliedSamples")? != 0
                || n(sample, "appliedCues")? != 0 || sample["confirmed"] != baseline["confirmed"]
                || sample["cue"] != baseline["cue"] {
                if self.numbered { progress["criteria"] = json!("not-met"); }
                bail!("Adjacent rendered frames changed state/cue or applied a fixed step, confirmation, or cue");
            }
        }
        if portable {
            let first_surface = self.acquired_surface(first)?;
            let second_surface = self.acquired_surface(second)?;
            let held_surface = &progress["hold"]["surface"];
            ensure!(first_surface["configurationLine"] == held_surface["configurationLine"]
                && second_surface["configurationLine"] == held_surface["configurationLine"]
                && n(held_surface, "stderrLine")? < n(&first_surface, "stderrLine")?
                && n(&first_surface, "stderrLine")? < n(&second_surface, "stderrLine")?,
                "Original primary surface was reconfigured or acquisitions were out of order");
            pair["first"]["surface"] = first_surface;
            pair["second"]["surface"] = second_surface;
        }
        pair["baseline"] = baseline;
        progress["pair"] = pair;
        ensure!(movement_ready, "Ordinary Movement readback unavailable for frame control");
        Ok(())
    }
}

fn consecutive(prior: &V, next: &V) -> Result<()> {
    for field in ["bevyFrame", "pf1Frame", "extractionOrdinal"] {
        ensure!(successor(n(prior, field)?)? == n(next, field)?,
            "Control samples are not consecutive in {field}");
    }
    ensure!(next["epoch"] == prior["epoch"]
        && n(&next["stdoutLines"], "sample")? > n(&prior["stdoutLines"], "sample")?,
        "Control samples are not consecutive within their Movement epoch");
    Ok(())
}

fn collect(snapshot: &mut Snapshot, progress: &mut V) -> Result<()> {
    ensure!(snapshot.control, "No frame control request for this process");
    let mut numbered = rows(&snapshot.log, CANDIDATE).next().is_some()
        || rows(&snapshot.log, SEARCH).next().is_some();
    let mut kinds = BTreeSet::new();
    for producer in [REQUEST, READBACK, ERROR] {
        for row in rows(&snapshot.log, producer) {
            let Some(kind) = row["kind"].as_str() else { continue };
            if NUMBERED.is_match(kind) { kinds.insert(kind.to_owned()); }
            if (kind.to_ascii_lowercase().starts_with("control-")
                && !matches!(kind, STALL | "control-first" | "control-second"))
                || (producer == READBACK && kind == STALL && row.get("attempt").is_some()) {
                numbered = true;
            }
        }
    }
    if numbered {
        progress["attempts"] = json!([]);
        progress["search"] = V::Null;
        progress["hold"] = V::Null;
    } else {
        kinds.extend(["control-first".to_owned(), "control-second".to_owned()]);
    }
    let movement_ready = snapshot.image("movement").is_ok_and(|image| image["status"] == INSPECT);
    let mut images = HashMap::new();
    let mut reports = Vec::new();
    for kind in std::iter::once(STALL.to_owned()).chain(kinds) {
        let mut entry = snapshot.image(&kind).unwrap_or_else(|err| {
            json!({"kind":kind,"status":"unavailable","reason":format!("{err:#}")})
        });
        if let Some(error) = rows(&snapshot.log, ERROR).find(|r| r["kind"] == kind) {
            entry["reason"] = error["error"].clone();
        }
        reports.push(entry.clone());
        images.insert(kind, entry);
    }
    progress["images"] = V::Array(reports);
    let evidence = Evidence {
        log: &snapshot.log, directory: &snapshot.directory, numbered,
        pf1: Pf1::read(snapshot)?, images,
    };
    evidence.check(progress, movement_ready, snapshot.report["capturePinnedByCollection"] == true)
}

pub(super) fn review(snapshot: &mut Snapshot, work: &Path) -> Result<V> {
    let mut progress = json!({
        "status":"unavailable", "criteria":"inconclusive",
        "requested":snapshot.control, "scope":"client-render-control"
    });
    if let Err(error) = collect(snapshot, &mut progress) {
        progress["reason"] = json!(format!("{error:#}"));
        let partial = work.join("control-partial.json");
        let file = std::fs::File::create_new(&partial)
            .with_context(|| format!("Preserving frame-control evidence at {} after {error:#}", partial.display()))?;
        serde_json::to_writer_pretty(file, &progress)?;
        bail!("{} {error:#} (see {})", text(&progress, "criteria")?, partial.display());
    }
    progress["status"] = json!(INSPECT);
    progress["criteria"] = json!(INSPECT);
    Ok(progress)
}
