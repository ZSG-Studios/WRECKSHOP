// A synthetic closed launcher directory with one client A. Every pin is taken
// from the bytes written here, so `load` reaches its mode and scope check.
struct ClosedRun(std::path::PathBuf);

impl Drop for ClosedRun {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

fn put(path: &Path, text: &str) -> Result<String> {
    fs::write(path, text)?;
    Ok(strict::digest(text.as_bytes()))
}

fn closed_run(name: &str, mode: &str, scope: &str) -> Result<ClosedRun> {
    let root = std::env::temp_dir().join(format!("wreckshop-frames-{}-{name}", std::process::id()));
    fs::create_dir(&root)?;
    let run = ClosedRun(root.clone());
    let dir = root.join("A");
    let frames = root.join("frames").join("A");
    fs::create_dir(&dir)?;
    fs::create_dir_all(&frames)?;
    let (session, process, pid, child_capture) = (10_u64, 12_u64, 100_u64, "0123456789abcdef0123456789abcdef");

    let lines = [
        "client_frame_readback_request kind=movement attempt=1 screen=Movement bevy_frame=125",
        "client_render_extraction bevy_frame=125 screen=Movement epoch=Some(7) confirmed_tick=Some(94) pf1_frame=Some(1) pf1_status=queued",
        "client_frame_readback kind=movement screen=Movement bevy_frame=125",
        "client_leave phase=requested scope=local epoch=7 tick=96",
        "client_leave phase=disconnected scope=local epoch=7",
    ];
    let stdout = lines.join("\n");
    let stdout_sha = put(&dir.join("stdout.log"), &stdout)?;
    let stderr_sha = put(&dir.join("stderr.log"), "")?;
    let streams = json!([
        {"name": "stdout", "state": "closed", "bytes": stdout.len()},
        {"name": "stderr", "state": "closed", "bytes": 0}
    ]);
    let terminal = json!({"schema": 1, "pid": pid, "code": 0, "held": false, "remaining": [],
        "cancelled": false, "timed_out": false, "cleanup_failed": false,
        "capture_status": {"schema": 1, "final": true, "capture": child_capture, "pid": pid,
            "streams": streams.clone()}});
    let terminal_sha = put(&dir.join("terminal.json"), &terminal.to_string())?;

    let header = json!({"kind": "capture", "schemaVersion": 1, "role": "client", "runId": session,
        "sessionId": session, "process": process}).to_string();
    let sample = json!({"kind": "frame", "sequence": 1, "elapsedNs": 1, "frame": 1}).to_string();
    let end = json!({"kind": "end", "attempted": 1, "written": 1, "droppedRecords": 0}).to_string();
    let trace = root.join("A.trace.jsonl");
    let trace_sha = put(&trace, &[header.as_str(), sample.as_str(), end.as_str()].join("\n"))?;

    let plan = json!({"SchemaVersion": 1, "Mode": mode, "Subject": "experiences/movement/multiplayer",
        "Experience": "movement", "AnchorTick": 400});
    let plan_sha = put(&root.join("materialized-plan.json"), &plan.to_string())?;

    let visual = json!({"name": "movement.png", "process": process, "frame": "125", "epoch": "Some(7)",
        "tick": "Some(94)", "sha256": "0",
        "status": "original-readback-retained; independent-pixel-and-PF1-review-pending",
        "requestLine": 1, "requestRaw": lines[0], "extractionLine": 2, "extractionRaw": lines[1],
        "readbackLine": 3, "originalRaw": lines[2]});
    let stop = json!({"verdict": "client-local-disconnect", "epoch": 7, "requestedTick": 96});
    let mut record = json!({"identity": process, "run": session, "session": session, "role": "A",
        "native_capture": child_capture, "attempt": 1, "pid": pid, "stop_mode": "Clean",
        "stop_requested": true, "stop": stop.clone(), "frameControlRequested": false,
        "visual": visual, "baselineEpoch": "7"});
    record["directory"] = json!(dir);
    record["frames"] = json!(frames);
    record["capture"] = json!(trace);
    record["source_file"] = json!(trace);
    record["sourceSha256"] = json!(trace_sha);
    record["stdout"] = json!(dir.join("stdout.log"));
    record["stderr"] = json!(dir.join("stderr.log"));
    record["stdoutSha256"] = json!(stdout_sha);
    record["stderrSha256"] = json!(stderr_sha);
    record["terminalSha256"] = json!(terminal_sha);
    record["capture_header"] = json!({"originalRaw": header});
    record["capture_end"] = json!({"originalRaw": end});

    let collection = json!({"schemaVersion": 1, "scope": scope, "mode": mode, "runId": "synthetic-run",
        "sessionId": session, "planSha256": plan_sha,
        "status": "original-collection-only; independent-closed-review-required",
        "records": {"A": record}});
    let collection_sha = put(&root.join("daybreak-collection.json"), &collection.to_string())?;

    let child = json!({"role": "A", "directory": "A", "capture": child_capture, "attempt": 1, "pid": pid,
        "identity": process, "substep": "complete", "cleanup_failed": false, "code": 0, "outer": 0,
        "stop": "Clean", "stopDiagnostics": stop, "frameControlRequested": false,
        "terminal_sha256": terminal_sha, "streams": streams});
    let mut launcher = json!({"command": "live-session", "schema": 1, "result": "pass", "released": true,
        "host": "windows", "target": "windows", "arch": "x86_64", "evidenceLayer": PORTABLE_LAYER});
    launcher["daybreakEvidence"] = json!({"path": "daybreak-collection.json", "sha256": collection_sha});
    launcher["scope"] = json!(if mode == "Full" { "windows-live" } else { scope });
    launcher["collectionScope"] = json!(scope);
    launcher["roleIdentities"] = json!({"A": process});
    launcher["processes"] = json!([child]);
    launcher["anchorTick"] = json!(400);
    launcher["runId"] = json!("synthetic-run");
    let mut receipt = json!({"launcher": "launcher.json", "exitCode": 0, "result": "pass",
        "evidenceLayer": PORTABLE_LAYER, "run": "synthetic-run"});
    for manifest in [&mut launcher, &mut receipt] {
        manifest["subject"] = json!("experiences/movement/multiplayer");
        manifest["sessionId"] = json!(session);
        manifest["mode"] = json!(mode);
        manifest["materializedPlan"] = json!("materialized-plan.json");
        manifest["materializedPlanSha256"] = json!(plan_sha);
    }
    receipt["launcherSha256"] = json!(put(&root.join("launcher.json"), &launcher.to_string())?);
    put(&root.join("result.json"), &receipt.to_string())?;
    Ok(run)
}

fn refusal(name: &str, mode: &str, scope: &str) -> Result<String> {
    let run = closed_run(name, mode, scope)?;
    Ok(load(&run.0, "A").err().context("Mixed or unknown collection was read")?.to_string())
}
