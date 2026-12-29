//! Join the public, closed Xmake session to the original client capture.
//! No role admission, control authorization or live acceptance is derived here.
use super::*;

fn ordinary_file(path: &Path) -> Result<Vec<u8>> {
    ensure!(path.symlink_metadata()?.file_type().is_file(), "Not an ordinary file: {}", path.display());
    Ok(fs::read(path)?)
}

fn original(path: &Path, pin: &V) -> Result<Vec<u8>> {
    let bytes = ordinary_file(path)?;
    ensure!(pin.as_str().is_some_and(|s| s.eq_ignore_ascii_case(&strict::digest(&bytes))),
        "Changed original {}", path.display());
    Ok(bytes)
}

fn recorded(row: &V, field: &str, expected: &Path) -> Result<()> {
    ensure!(scene::path_matches(text(row, field)?, expected)?, "Foreign client {field} path");
    Ok(())
}

fn started<'a>(launcher: &'a V, role: &str, record: &V) -> Result<&'a V> {
    let mut rows = launcher["processes"].as_array().context("Missing launcher process list")?
        .iter().filter(|r| r["role"] == role);
    let child = rows.next().context("Missing original client process")?;
    let capture = text(record, "native_capture")?;
    // The closed launcher separates the requested stop from its diagnostics.
    // Earlier supervisor manifests stored the diagnostics directly in stop.
    let diagnostics = if launcher["evidenceLayer"] == "launcher-collection" {
        ensure!(child["stop"] == record["stop_mode"], "Different original stop mode");
        &child["stopDiagnostics"]
    } else {
        &child["stop"]
    };
    ensure!(rows.next().is_none() && child["directory"] == role && child["capture"] == capture
        && capture.len() == 32 && capture.bytes().all(|c| c.is_ascii_hexdigit())
        && child["attempt"] == record["attempt"] && n(record, "attempt")? > 0
        && child["pid"] == record["pid"] && n(record, "pid")? > 0
        && child["substep"] == "complete" && child["cleanup_failed"] == false
        && child["code"] == 0 && child["outer"] == 0 && record["stop_mode"] == "Clean"
        && record["stop_requested"] == true && diagnostics == &record["stop"],
        "Missing or inconsistent original clean client stop");
    Ok(child)
}

pub(super) fn stop_identity(record: &V, stdout: &str, blank: bool) -> Result<()> {
    let stop = &record["stop"];
    let lines: Vec<_> = stdout.lines().filter(|line| line.starts_with("client_leave ")).collect();
    let visual = &record["visual"];
    if blank {
        ensure!(stop["verdict"] == "blank-local-exit" && record.get("baselineEpoch").is_none()
            && stop.get("epoch").is_none() && visual["epoch"] == "None" && visual["tick"] == "None"
            && lines == ["client_leave phase=local_exit scope=no_session epoch=none"],
            "Blank local exit or absent session state differs");
    } else {
        let epoch = n(stop, "epoch")?;
        let tick = n(stop, "requestedTick")?;
        ensure!(stop["verdict"] == "client-local-disconnect" && epoch > 0
            && record["baselineEpoch"] == epoch.to_string() && visual["epoch"] == format!("Some({epoch})")
            && lines.len() == 2
            && lines[0] == format!("client_leave phase=requested scope=local epoch={epoch} tick={tick}")
            && lines[1] == format!("client_leave phase=disconnected scope=local epoch={epoch}"),
            "Movement baseline, extraction or original local disconnect differs");
    }
    Ok(())
}

fn logs(dir: &Path, child: &V, record: &V) -> Result<[Vec<u8>; 2]> {
    recorded(record, "directory", dir)?;
    ensure!(dir.symlink_metadata()?.file_type().is_dir(), "Redirected client directory");
    let terminal = original(&dir.join("terminal.json"), &child["terminal_sha256"])?;
    ensure!(record["terminalSha256"] == strict::digest(&terminal), "Terminal pin differs");
    let closed = strict::parse(std::str::from_utf8(&terminal)?)?;
    let final_state = &closed["capture_status"];
    ensure!(closed["schema"] == 1 && closed["pid"] == child["pid"] && closed["code"] == 0
        && closed["held"] == false && closed["remaining"] == json!([]) && closed["cancelled"] == false
        && closed["timed_out"] == false && closed["cleanup_failed"] == false
        && final_state["schema"] == 1 && final_state["final"] == true
        && final_state["capture"] == child["capture"] && final_state["pid"] == child["pid"]
        && final_state["streams"] == child["streams"]
        && child["streams"].as_array().is_some_and(|rows| rows.len() == 2),
        "Unclosed or foreign client stream capture");
    let mut result = [Vec::new(), Vec::new()];
    for (i, name) in ["stdout", "stderr"].into_iter().enumerate() {
        let path = dir.join(format!("{name}.log"));
        recorded(record, name, &path)?;
        let bytes = original(&path, &record[format!("{name}Sha256")])?;
        let stream = &child["streams"][i];
        ensure!(stream["name"] == name && stream["state"] == "closed" && stream["bytes"] == bytes.len(),
            "Incomplete {name} log");
        result[i] = bytes;
    }
    Ok(result)
}

// Validate the retained request, extraction and readback against source lines,
// never the projection alone. Pixel decoding follows in Snapshot::readback.
pub(super) fn witness(visual: &V, stdout: &str, process: u64, blank: bool) -> Result<()> {
    let (kind, screen) = if blank { ("blank", "Blank") } else { ("movement", "Movement") };
    ensure!(visual["name"] == format!("{kind}.png") && visual["process"] == process
        && visual["status"] == "original-readback-retained; independent-pixel-and-PF1-review-pending",
        "Missing original {screen} readback witness");
    let mut previous = 0;
    for (index, raw, producer) in [
        ("requestLine", "requestRaw", "client_frame_readback_request"),
        ("extractionLine", "extractionRaw", "client_render_extraction"),
        ("readbackLine", "originalRaw", "client_frame_readback"),
    ] {
        let line = usize::try_from(n(visual, index)?)?;
        ensure!(line > previous, "{screen} witness line order differs");
        let actual = stdout.lines().nth(line - 1).context("Original witness line missing")?;
        ensure!(visual[raw] == actual, "{screen} witness differs from {raw}");
        let row = scene::parse(actual, line, false)?;
        ensure!(row["producer"] == producer && row["screen"] == screen
            && row["bevy_frame"] == text(visual, "frame")?, "{screen} witness frame differs");
        if producer == "client_render_extraction" {
            ensure!(row["epoch"] == text(visual, "epoch")? && row["confirmed_tick"] == text(visual, "tick")?,
                "{screen} witness epoch or tick differs");
        } else {
            ensure!(row["kind"] == kind, "Foreign {screen} request or readback");
        }
        previous = line;
    }
    Ok(())
}

// Retain only the requested image candidates from the lossless, ordered stream.
// Defer their semantic checks so a bad Contact cannot erase an earlier Movement receipt.
fn image_candidates(log: &[V], rows: Vec<V>) -> BTreeMap<u64,V> {
    use std::collections::BTreeSet;
    let bevy: BTreeSet<_> = log.iter().filter(|r| r["producer"] == "client_frame_readback"
        && matches!(r["kind"].as_str(), Some("movement" | "contact")))
        .filter_map(|r| r["bevy_frame"].as_str()).collect();
    let keys: BTreeSet<_> = log.iter().filter(|r| r["producer"] == "client_render_extraction"
        && r["bevy_frame"].as_str().is_some_and(|id| bevy.contains(id)))
        .filter_map(|r| option(r["pf1_frame"].as_str()?).ok().flatten()).collect();
    rows.into_iter().filter_map(|row| {
        let id = row["frame"].as_u64()?;
        keys.contains(&id).then_some((id,row))
    }).collect()
}

pub(super) fn image_sample(frame: &V, extraction: &V, size: [u32;2]) -> Result<()> {
    let id = n(frame,"frame")?;
    queued(extraction,id)?;
    let extent = json!({"value":size});
    ensure!(frame["kind"] == "frame" && id > 0 && n(frame,"sequence")? > 0
        && extraction["epoch"] == format!("Some({})", n(frame,"epoch")?)
        && extraction["confirmed_tick"] == format!("Some({})", n(frame,"confirmedTick")?)
        && frame["renderExtent"] == extent && frame["outputExtent"] == extent,
        "Original PF1 image identity or viewport differs");
    Ok(())
}

pub(super) fn load(root: &Path, role: &str) -> Result<Snapshot> {
    let offset = match role {
        "A" => 2, "B" => 3, "BClean" => 4, "BCrash" => 5, "Blank" => 6,
        _ => bail!("No closed client producer for {role}"),
    };
    let blank = role == "Blank";
    ensure!(root.symlink_metadata()?.file_type().is_dir(), "Redirected launcher directory");
    let result = ordinary_file(&root.join("result.json"))?;
    let receipt = strict::parse(std::str::from_utf8(&result)?)?;
    let launcher = original(&root.join("launcher.json"), &receipt["launcherSha256"])?;
    let launcher = strict::parse(std::str::from_utf8(&launcher)?)?;
    ensure!(receipt["launcher"] == "launcher.json" && receipt["exitCode"] == 0 && receipt["result"] == "pass"
        && launcher["command"] == "live-session" && launcher["schema"] == 1 && launcher["result"] == "pass"
        && launcher["released"] == true && launcher["host"] == "windows" && launcher["target"] == "windows"
        && launcher["arch"] == "x86_64", "Expected a closed original Windows session");
    let collection_path = root.join("daybreak-collection.json");
    let bytes = if launcher["evidenceLayer"] == "launcher-collection" {
        let evidence = &launcher["daybreakEvidence"];
        ensure!(evidence["path"] == "daybreak-collection.json", "Foreign original collection path");
        original(&collection_path, &evidence["sha256"])?
    } else {
        ordinary_file(&collection_path)?
    };
    let collection = strict::parse(std::str::from_utf8(&bytes)?)?;
    let scope = match text(&collection, "mode")? {
        "Full" => "windows-live-full",
        "EarlyMovement" => "windows-live-early-movement",
        "H11" => "windows-live-h11",
        "OfflineLocal" => "windows-live-offline-local",
        "LaneLimit" => "windows-live-lane-limit",
        "Protocol" => "windows-live-protocol",
        "RejoinVariant" => "windows-live-rejoin-variants",
        _ => bail!("Unsupported closed Movement collection"),
    };
    let plan = original(&root.join("materialized-plan.json"), &collection["planSha256"])?;
    let plan = strict::parse(std::str::from_utf8(&plan)?)?;
    let run = text(&collection, "runId")?;
    let session = n(&collection, "sessionId")?;
    let record = &collection["records"][role];
    let process = n(record, "identity")?;
    ensure!(collection["schemaVersion"] == 1 && collection["scope"] == scope
        && collection["status"] == "original-collection-only; independent-closed-review-required"
        && plan["SchemaVersion"] == 1 && plan["Mode"] == collection["mode"]
        && plan["Subject"] == "experiences/movement/multiplayer" && plan["Experience"] == "movement"
        && session > 0 && record["run"] == session && record["session"] == session
        && session.checked_add(offset) == Some(process) && record["role"] == role
        && (!matches!(role, "Blank" | "BCrash") || collection["mode"] == "Full"), "Collection, plan or client identity differs");
    let child = started(&launcher, role, record)?;
    let [stdout, stderr] = logs(&root.join(role), child, record)?;
    let stdout = std::str::from_utf8(&stdout)?;
    let visual = &record["visual"];
    stop_identity(record, stdout, blank)?;
    witness(visual, stdout, process, blank)?;
    let directory = root.join("frames").join(role);
    recorded(record, "frames", &directory)?;
    ensure!(root.join("frames").symlink_metadata()?.file_type().is_dir()
        && directory.symlink_metadata()?.file_type().is_dir(), "Redirected frame directory");
    let trace = root.join(format!("{role}.trace.jsonl"));
    recorded(record, "capture", &trace)?;
    // The Blank producer pins stdout as its public source. Require the real
    // closed PF1 trace as well, recording its local digest separately.
    let wire = if blank {
        recorded(record, "source_file", &root.join(role).join("stdout.log"))?;
        ensure!(record["sourceSha256"] == record["stdoutSha256"], "Blank source pin differs");
        ordinary_file(&trace)?
    } else {
        recorded(record, "source_file", &trace)?;
        original(&trace, &record["sourceSha256"])?
    };
    let capture_sha = strict::digest(&wire);
    let wire = std::str::from_utf8(&wire)?;
    let first = wire.lines().next().context("Missing PF1 header")?;
    let last = wire.lines().next_back().context("Missing PF1 footer")?;
    let header = strict::parse(first)?;
    let capture = crate::timing::capture::read(wire, &json!({"runId":session,"sessionId":session}),
        &json!({"process":process}), false)?;
    ensure!(capture.finished && !capture.rows.is_empty() && capture.dropped == 0 && capture.gaps.is_empty()
        && (blank || (record["capture_header"]["originalRaw"] == first && record["capture_end"]["originalRaw"] == last)),
        "Incomplete or changed original PF1 capture");
    let control = match (child.get("frameControlRequested"), record.get("frameControlRequested")) {
        (None, None) => false,
        (Some(flag), Some(value)) if flag == value => flag.as_bool().context("Invalid original frame-control selection")?,
        _ => bail!("Original launcher and collection frame-control selections differ"),
    };
    ensure!(!control || (role == "A" && collection["mode"] == "EarlyMovement"),
        "Ineligible original frame-control selection");
    let mut log = log_rows(stdout.as_bytes(), control, false)?;
    if control { log.extend(log_rows(stderr.as_slice(), true, true)?); }
    let mut report = json!({"schemaVersion":1,"scope":"rendered-window-readback","role":role,
        "status":"unavailable","runId":run,"sessionId":session,"process":process,"pid":record["pid"],
        "frames":[],"collectionSha256":strict::digest(&bytes),"captureSha256":capture_sha,
        "capturePinnedByCollection":!blank});
    let pin = if blank { "blankSha256" } else { "movementSha256" };
    report[pin] = json!(text(visual,"sha256")?);
    if !control && stdout.lines().any(|line| line.starts_with("client_frame_control_")) {
        report["frameControl"] = json!({"status":"unavailable","criteria":"inconclusive",
            "reason":"Missing independent launcher frameControlRequested selection"});
    }
    let samples = Some(image_candidates(&log, capture.rows));
    Ok(Snapshot {control, log, trace, header, directory, report, samples, images:BTreeMap::new()})
}
